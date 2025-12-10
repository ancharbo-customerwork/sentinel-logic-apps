# Rollback Strategies

This document outlines feasible rollback strategies for Sentinel Logic App deployments when issues occur.

## Rollback Philosophy

**Key Principles**:
1. **Speed**: Fast recovery is critical for production systems
2. **Safety**: Rollback should not cause additional issues
3. **Automation**: Minimize manual intervention
4. **Validation**: Verify rollback success
5. **Root Cause**: Rollback buys time, not a permanent fix

## Rollback Strategies Overview

| Strategy | Speed | Risk | Use Case | Automation |
|----------|-------|------|----------|------------|
| **Slot Swap Rollback** | Instant | Very Low | Blue-Green deployments | Full |
| **Version Rollback** | Fast (2-5 min) | Low | Tagged releases | High |
| **Infrastructure Rollback** | Medium (5-10 min) | Medium | Infrastructure changes | Medium |
| **Manual Workflow Disable** | Instant | Low | Specific workflow issues | Partial |
| **Database Rollback** | Slow (10-30 min) | High | State corruption | Low |

## Strategy 1: Deployment Slot Rollback (RECOMMENDED)

### Overview

Use Azure deployment slots for zero-downtime deployments and instant rollback.

### Architecture

```
Production Slot (Active)  ◄─── User Traffic
         │
         │ Deploy to Staging
         ▼
Staging Slot (New Version) ◄─── Validation
         │
         │ Swap if validated
         ▼
Production Slot (New Version) ◄─── User Traffic
         │
         │ Rollback = Swap back
         ▼
Production Slot (Old Version) ◄─── User Traffic
```

### Implementation

**Enable Deployment Slots (Bicep)**:

```bicep
resource logicApp 'Microsoft.Web/sites@2022-03-01' = {
  name: logicAppName
  location: location
  kind: 'functionapp,workflowapp'
  properties: {
    // ... other properties
  }
}

resource stagingSlot 'Microsoft.Web/sites/slots@2022-03-01' = {
  name: 'staging'
  parent: logicApp
  location: location
  kind: 'functionapp,workflowapp'
  properties: {
    // ... same as production
  }
}
```

**Deployment with Slot Swap**:

```yaml
name: Deploy with Slot Swap

on:
  push:
    branches: [main]

jobs:
  deploy-and-swap:
    runs-on: ubuntu-latest
    environment: production
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS }}
      
      # Deploy to staging slot
      - name: Deploy to Staging Slot
        uses: azure/webapps-deploy@v2
        with:
          app-name: la-sentinel-prod
          slot-name: staging
          package: ./logic-apps
      
      # Warm up staging slot
      - name: Warm Up Staging
        run: |
          sleep 30
          curl -f https://la-sentinel-prod-staging.azurewebsites.net/api/health || exit 1
      
      # Run smoke tests against staging
      - name: Smoke Tests on Staging
        run: |
          npm run test:smoke -- --target=staging
      
      # Swap slots
      - name: Swap Slots
        id: swap
        run: |
          az webapp deployment slot swap \
            --name la-sentinel-prod \
            --resource-group ${{ secrets.RESOURCE_GROUP }} \
            --slot staging \
            --target-slot production
      
      # Validate production
      - name: Validate Production
        run: |
          sleep 10
          curl -f https://la-sentinel-prod.azurewebsites.net/api/health
      
      # Auto-rollback on failure
      - name: Rollback on Failure
        if: failure()
        run: |
          echo "Deployment validation failed, swapping back..."
          az webapp deployment slot swap \
            --name la-sentinel-prod \
            --resource-group ${{ secrets.RESOURCE_GROUP }} \
            --slot staging \
            --target-slot production
```

**Manual Rollback**:

```bash
# Instant rollback - swap slots back
az webapp deployment slot swap \
  --name la-sentinel-prod \
  --resource-group rg-sentinel-prod \
  --slot staging \
  --target-slot production
```

## Strategy 2: Version-Based Rollback

### Tag-Based Versioning

**Create Version Tags**:

```yaml
- name: Create Version Tag
  run: |
    VERSION="v$(date +%Y%m%d)-${{ github.run_number }}"
    git tag $VERSION
    git push origin $VERSION
    echo "VERSION=$VERSION" >> $GITHUB_ENV
    
    # Store deployment metadata
    az storage blob upload \
      --account-name stdeployments \
      --container-name versions \
      --name $VERSION.json \
      --data '{
        "version": "'$VERSION'",
        "commit": "${{ github.sha }}",
        "timestamp": "'$(date -u +%Y-%m-%dT%H:%M:%SZ)'",
        "deployer": "${{ github.actor }}"
      }'
```

### Rollback Workflow

**File**: `.github/workflows/rollback.yml`

```yaml
name: Rollback Deployment

on:
  workflow_dispatch:
    inputs:
      target-version:
        description: 'Version tag to rollback to (e.g., v20240115-123)'
        required: true
        type: string
      environment:
        description: 'Environment to rollback'
        required: true
        type: choice
        options:
          - dev
          - prod
      skip-approval:
        description: 'Skip approval for emergency rollback'
        required: false
        type: boolean
        default: false

jobs:
  validate-version:
    runs-on: ubuntu-latest
    outputs:
      version-exists: ${{ steps.check.outputs.exists }}
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
        with:
          fetch-depth: 0  # Get all history and tags
      
      - name: Validate Version Tag
        id: check
        run: |
          if git rev-parse ${{ github.event.inputs.target-version }} >/dev/null 2>&1; then
            echo "exists=true" >> $GITHUB_OUTPUT
            echo "✅ Version ${{ github.event.inputs.target-version }} exists"
          else
            echo "exists=false" >> $GITHUB_OUTPUT
            echo "❌ Version ${{ github.event.inputs.target-version }} not found"
            exit 1
          fi

  approval:
    needs: validate-version
    if: ${{ !github.event.inputs.skip-approval }}
    runs-on: ubuntu-latest
    environment: production-rollback
    steps:
      - name: Manual Approval
        run: |
          echo "🚨 Rollback to ${{ github.event.inputs.target-version }} approved"

  rollback:
    needs: [validate-version, approval]
    if: |
      always() && 
      needs.validate-version.result == 'success' &&
      (needs.approval.result == 'success' || needs.approval.result == 'skipped')
    runs-on: ubuntu-latest
    
    steps:
      - name: Checkout Target Version
        uses: actions/checkout@v3
        with:
          ref: ${{ github.event.inputs.target-version }}
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS }}
      
      - name: Create Rollback Tag
        run: |
          ROLLBACK_TAG="rollback-to-${{ github.event.inputs.target-version }}-$(date +%Y%m%d%H%M%S)"
          git tag $ROLLBACK_TAG
          git push origin $ROLLBACK_TAG
          echo "ROLLBACK_TAG=$ROLLBACK_TAG" >> $GITHUB_ENV
      
      - name: Deploy Previous Version
        uses: azure/webapps-deploy@v2
        with:
          app-name: la-sentinel-${{ github.event.inputs.environment }}
          package: ./logic-apps
      
      - name: Verify Rollback
        run: |
          echo "⏳ Waiting for deployment to stabilize..."
          sleep 30
          
          # Health check
          HEALTH_URL="https://la-sentinel-${{ github.event.inputs.environment }}.azurewebsites.net/api/health"
          if curl -f $HEALTH_URL; then
            echo "✅ Rollback successful"
          else
            echo "❌ Rollback health check failed"
            exit 1
          fi
      
      - name: Update Monitoring
        run: |
          # Create annotation in Application Insights
          az rest --method PUT \
            --uri "https://management.azure.com/.../Annotations?api-version=2015-05-01" \
            --body '{
              "AnnotationName": "Rollback",
              "EventTime": "'$(date -u +%Y-%m-%dT%H:%M:%SZ)'",
              "Category": "Deployment",
              "Properties": "{\"RollbackTo\":\"${{ github.event.inputs.target-version }}\"}"
            }'
      
      - name: Notify Team
        if: always()
        run: |
          STATUS="${{ job.status }}"
          curl -X POST ${{ secrets.TEAMS_WEBHOOK }} \
            -H 'Content-Type: application/json' \
            -d '{
              "text": "🔄 Rollback '$STATUS': Environment ${{ github.event.inputs.environment }} rolled back to ${{ github.event.inputs.target-version }}"
            }'
```

## Strategy 3: Infrastructure Rollback

### ARM/Bicep Template Versioning

**Store Template Versions**:

```yaml
- name: Archive Infrastructure Template
  run: |
    VERSION="${{ env.VERSION }}"
    
    # Upload to blob storage
    az storage blob upload \
      --account-name stdeployments \
      --container-name infrastructure \
      --name "$VERSION/main.bicep" \
      --file infrastructure/bicep/main.bicep
    
    az storage blob upload \
      --account-name stdeployments \
      --container-name infrastructure \
      --name "$VERSION/parameters.json" \
      --file infrastructure/parameters/prod.parameters.json
```

**Rollback Infrastructure**:

```bash
# List available versions
az storage blob list \
  --account-name stdeployments \
  --container-name infrastructure \
  --output table

# Download previous version
VERSION="v20240101-100"
az storage blob download \
  --account-name stdeployments \
  --container-name infrastructure \
  --name "$VERSION/main.bicep" \
  --file /tmp/main.bicep

az storage blob download \
  --account-name stdeployments \
  --container-name infrastructure \
  --name "$VERSION/parameters.json" \
  --file /tmp/parameters.json

# Deploy previous version
az deployment group create \
  --resource-group rg-sentinel-prod \
  --template-file /tmp/main.bicep \
  --parameters /tmp/parameters.json \
  --mode Incremental  # Use Incremental, not Complete
```

## Strategy 4: Workflow-Level Rollback

### Disable Specific Workflows

**Quick Disable**:

```bash
# Disable a problematic workflow
az logicapp workflow update \
  --name la-sentinel-prod \
  --resource-group rg-sentinel-prod \
  --workflow-name incident-enrichment \
  --state Disabled

# Re-enable after fix
az logicapp workflow update \
  --name la-sentinel-prod \
  --resource-group rg-sentinel-prod \
  --workflow-name incident-enrichment \
  --state Enabled
```

**Automated Workflow Disable on Errors**:

```yaml
name: Monitor and Disable Failing Workflows

on:
  schedule:
    - cron: '*/5 * * * *'  # Every 5 minutes

jobs:
  check-and-disable:
    runs-on: ubuntu-latest
    
    steps:
      - name: Azure Login
        uses: azure/login@v1
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS }}
      
      - name: Check Workflow Health
        run: |
          # Query Application Insights for failures
          FAILURE_RATE=$(az monitor app-insights query \
            --app ${{ secrets.APP_INSIGHTS_NAME }} \
            --analytics-query "requests | where timestamp > ago(10m) | extend workflow = tostring(customDimensions.workflowName) | summarize FailureRate = round(countif(success == false) * 100.0 / count(), 2) by workflow | where FailureRate > 50" \
            --output tsv)
          
          if [ -n "$FAILURE_RATE" ]; then
            # Parse and disable failing workflows
            while IFS=$'\t' read -r workflow rate; do
              echo "🚨 Disabling workflow $workflow (failure rate: $rate%)"
              
              az logicapp workflow update \
                --name la-sentinel-prod \
                --resource-group ${{ secrets.RESOURCE_GROUP }} \
                --workflow-name "$workflow" \
                --state Disabled
              
              # Alert team
              curl -X POST ${{ secrets.TEAMS_WEBHOOK }} \
                -d "{\"text\": \"⚠️ Workflow $workflow automatically disabled due to high failure rate ($rate%)\"}"
            done <<< "$FAILURE_RATE"
          fi
```

## Strategy 5: Configuration Rollback

### App Settings Rollback

**Backup Configuration**:

```yaml
- name: Backup Current Configuration
  run: |
    az webapp config appsettings list \
      --name la-sentinel-prod \
      --resource-group ${{ secrets.RESOURCE_GROUP }} \
      --output json > /tmp/appsettings-backup-$(date +%Y%m%d%H%M%S).json
    
    # Upload to storage
    az storage blob upload \
      --account-name stdeployments \
      --container-name config-backups \
      --name "appsettings-$(date +%Y%m%d%H%M%S).json" \
      --file /tmp/appsettings-backup-*.json
```

**Restore Configuration**:

```bash
# List backups
az storage blob list \
  --account-name stdeployments \
  --container-name config-backups \
  --output table

# Download backup
az storage blob download \
  --account-name stdeployments \
  --container-name config-backups \
  --name "appsettings-20240115120000.json" \
  --file /tmp/restore.json

# Restore settings
az webapp config appsettings set \
  --name la-sentinel-prod \
  --resource-group rg-sentinel-prod \
  --settings @/tmp/restore.json
```

## Automated Rollback Triggers

### Health Check Based Rollback

```yaml
- name: Post-Deployment Health Check
  id: health
  run: |
    for i in {1..5}; do
      if curl -f https://la-sentinel-prod.azurewebsites.net/api/health; then
        echo "healthy=true" >> $GITHUB_OUTPUT
        exit 0
      fi
      sleep 10
    done
    echo "healthy=false" >> $GITHUB_OUTPUT
    exit 1

- name: Automatic Rollback on Health Failure
  if: steps.health.outputs.healthy == 'false'
  run: |
    echo "🚨 Health check failed, initiating automatic rollback"
    
    # Trigger rollback workflow
    gh workflow run rollback.yml \
      -f target-version=${{ env.PREVIOUS_VERSION }} \
      -f environment=prod \
      -f skip-approval=true
```

### Error Rate Based Rollback

```yaml
- name: Monitor Error Rate
  run: |
    sleep 120  # Wait for metrics to populate
    
    ERROR_RATE=$(az monitor metrics list \
      --resource ${{ secrets.LOGICAPP_ID }} \
      --metric "RunsFailed" \
      --interval PT1M \
      --aggregation Total \
      --query "value[0].timeseries[0].data[-1].total" \
      -o tsv)
    
    if [ "$ERROR_RATE" -gt 10 ]; then
      echo "🚨 Error rate exceeded threshold: $ERROR_RATE"
      exit 1
    fi

- name: Rollback on High Error Rate
  if: failure()
  run: |
    # Initiate rollback
    echo "Triggering automatic rollback due to high error rate"
```

## Rollback Testing

### Test Rollback Procedure

```yaml
name: Test Rollback Procedure

on:
  schedule:
    - cron: '0 2 * * 1'  # Weekly on Monday at 2 AM
  workflow_dispatch:

jobs:
  test-rollback:
    runs-on: ubuntu-latest
    environment: dev  # Test in dev environment
    
    steps:
      - name: Deploy Test Version
        run: |
          echo "Deploying test version..."
          # Deploy current version
      
      - name: Create Checkpoint
        run: |
          CHECKPOINT_TAG="rollback-test-$(date +%Y%m%d%H%M%S)"
          git tag $CHECKPOINT_TAG
          echo "CHECKPOINT=$CHECKPOINT_TAG" >> $GITHUB_ENV
      
      - name: Deploy Breaking Change
        run: |
          echo "Deploying intentionally broken version..."
          # Deploy a known problematic version
      
      - name: Trigger Rollback
        run: |
          echo "Testing rollback procedure..."
          gh workflow run rollback.yml \
            -f target-version=${{ env.CHECKPOINT }} \
            -f environment=dev
      
      - name: Verify Rollback Success
        run: |
          sleep 60
          # Verify rollback worked
          
      - name: Report Results
        run: |
          echo "✅ Rollback test completed successfully"
```

## Emergency Procedures

### Critical Production Issue

**Immediate Actions** (< 5 minutes):

```bash
#!/bin/bash
# emergency-rollback.sh

set -e

echo "🚨 EMERGENCY ROLLBACK INITIATED"

# 1. Disable all workflows (immediate stop)
az logicapp stop \
  --name la-sentinel-prod \
  --resource-group rg-sentinel-prod

# 2. Swap to previous slot (if using slots)
az webapp deployment slot swap \
  --name la-sentinel-prod \
  --resource-group rg-sentinel-prod \
  --slot staging \
  --target-slot production

# 3. Restart with previous version
az logicapp start \
  --name la-sentinel-prod \
  --resource-group rg-sentinel-prod

# 4. Verify
sleep 10
curl -f https://la-sentinel-prod.azurewebsites.net/api/health

echo "✅ Emergency rollback completed"
```

### Partial Rollback

```bash
# Rollback only specific workflows
WORKFLOWS_TO_ROLLBACK=("incident-enrichment" "threat-investigation")

for workflow in "${WORKFLOWS_TO_ROLLBACK[@]}"; do
  echo "Rolling back workflow: $workflow"
  
  # Disable current
  az logicapp workflow update \
    --name la-sentinel-prod \
    --resource-group rg-sentinel-prod \
    --workflow-name "$workflow" \
    --state Disabled
  
  # Deploy previous version
  az logicapp workflow create \
    --name la-sentinel-prod \
    --resource-group rg-sentinel-prod \
    --workflow-name "$workflow" \
    --definition @"backups/$workflow/previous-version.json"
  
  # Enable
  az logicapp workflow update \
    --name la-sentinel-prod \
    --resource-group rg-sentinel-prod \
    --workflow-name "$workflow" \
    --state Enabled
done
```

## Post-Rollback Actions

### Checklist

- [ ] Verify all workflows are functioning
- [ ] Check Application Insights for errors
- [ ] Validate Sentinel integration
- [ ] Review recent incident processing
- [ ] Document the issue and rollback
- [ ] Schedule post-mortem
- [ ] Create bug ticket for the issue
- [ ] Update deployment procedures if needed
- [ ] Communicate status to stakeholders

### Post-Mortem Template

```markdown
# Rollback Post-Mortem

**Date**: [Date of rollback]
**Duration**: [How long until rollback completed]
**Impact**: [What was affected]

## Timeline
- HH:MM - Issue detected
- HH:MM - Rollback initiated
- HH:MM - Rollback completed
- HH:MM - Service restored

## Root Cause
[What caused the need for rollback]

## Resolution
[How the rollback was performed]

## Lessons Learned
- [Lesson 1]
- [Lesson 2]

## Action Items
- [ ] [Action 1]
- [ ] [Action 2]
```

## Best Practices

1. **Always tag releases**: Required for version-based rollback
2. **Test rollback procedures**: Regular drills in dev environment
3. **Keep previous versions**: Retain at least 3 previous versions
4. **Automate rollback**: Minimize manual steps
5. **Monitor post-rollback**: Ensure rollback was successful
6. **Document everything**: Clear rollback procedures
7. **Have multiple strategies**: Different scenarios need different approaches
8. **Practice in dev first**: Never try rollback procedure first time in production
9. **Use feature flags**: Enable gradual rollout and easy disable
10. **Communicate early**: Alert stakeholders immediately

## References

- [Azure Deployment Slots](https://docs.microsoft.com/azure/app-service/deploy-staging-slots)
- [Logic Apps Versioning](https://docs.microsoft.com/azure/logic-apps/logic-apps-azure-resource-manager-templates-overview)
- [Disaster Recovery Best Practices](https://docs.microsoft.com/azure/architecture/framework/resiliency/backup-and-recovery)
