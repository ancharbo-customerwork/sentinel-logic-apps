# Multi-Environment Deployment

This document explains how to handle deployments to multiple environments (Dev & Prod) for Sentinel Logic Apps.

## Environment Strategy

### Environment Overview

| Environment | Purpose | Branch | Auto-Deploy | Approval | Infrastructure |
|------------|---------|---------|-------------|----------|----------------|
| **Dev** | Development & Testing | `develop` | Yes | No | Shared resources |
| **Prod** | Production | `main` | Yes* | Yes | Dedicated, HA |

*Auto-deploy after approval

## Architecture

### Multi-Environment Infrastructure

```
┌─────────────────────────────────────┐
│         GitHub Repository           │
├─────────────────────────────────────┤
│  develop branch  │    main branch   │
│        │         │         │        │
│        ▼         │         ▼        │
│   [CI Pipeline]  │   [CI Pipeline]  │
│        │         │         │        │
│        ▼         │         ▼        │
│   Auto Deploy    │   Approval Gate  │
│        │         │         │        │
│        ▼         │         ▼        │
└────────┼─────────┴─────────┼────────┘
         │                   │
         ▼                   ▼
┌─────────────────┐ ┌─────────────────┐
│  Dev Environment│ │ Prod Environment│
├─────────────────┤ ├─────────────────┤
│ • Smaller SKU   │ │ • Production SKU│
│ • Shared infra  │ │ • HA enabled    │
│ • Test data     │ │ • Prod data     │
│ • Quick cycles  │ │ • Monitoring    │
└─────────────────┘ └─────────────────┘
```

## Configuration Management

### Parameter Files Strategy

Use environment-specific parameter files:

```
infrastructure/
└── parameters/
    ├── dev.parameters.json
    ├── prod.parameters.json
    └── shared.parameters.json
```

### Dev Parameters Example

**File**: `infrastructure/parameters/dev.parameters.json`

```json
{
  "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#",
  "contentVersion": "1.0.0.0",
  "parameters": {
    "environment": {
      "value": "dev"
    },
    "location": {
      "value": "eastus"
    },
    "logicAppName": {
      "value": "la-sentinel-dev"
    },
    "sku": {
      "value": "WS1"
    },
    "appServicePlanName": {
      "value": "asp-sentinel-dev"
    },
    "storageAccountName": {
      "value": "stsentinelladev"
    },
    "keyVaultName": {
      "value": "kv-sentinel-la-dev"
    },
    "appInsightsName": {
      "value": "ai-sentinel-la-dev"
    },
    "logAnalyticsWorkspaceId": {
      "value": "/subscriptions/{sub-id}/resourceGroups/rg-sentinel-dev/providers/Microsoft.OperationalInsights/workspaces/law-sentinel-dev"
    },
    "enableHighAvailability": {
      "value": false
    },
    "minInstances": {
      "value": 1
    },
    "maxInstances": {
      "value": 3
    },
    "tags": {
      "value": {
        "Environment": "Development",
        "CostCenter": "IT",
        "Project": "Sentinel-LogicApps"
      }
    }
  }
}
```

### Prod Parameters Example

**File**: `infrastructure/parameters/prod.parameters.json`

```json
{
  "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#",
  "contentVersion": "1.0.0.0",
  "parameters": {
    "environment": {
      "value": "prod"
    },
    "location": {
      "value": "eastus"
    },
    "logicAppName": {
      "value": "la-sentinel-prod"
    },
    "sku": {
      "value": "WS2"
    },
    "appServicePlanName": {
      "value": "asp-sentinel-prod"
    },
    "storageAccountName": {
      "value": "stsentinellaprod"
    },
    "keyVaultName": {
      "value": "kv-sentinel-la-prod"
    },
    "appInsightsName": {
      "value": "ai-sentinel-la-prod"
    },
    "logAnalyticsWorkspaceId": {
      "value": "/subscriptions/{sub-id}/resourceGroups/rg-sentinel-prod/providers/Microsoft.OperationalInsights/workspaces/law-sentinel-prod"
    },
    "enableHighAvailability": {
      "value": true
    },
    "minInstances": {
      "value": 2
    },
    "maxInstances": {
      "value": 10
    },
    "tags": {
      "value": {
        "Environment": "Production",
        "CostCenter": "IT",
        "Project": "Sentinel-LogicApps",
        "Criticality": "High"
      }
    }
  }
}
```

## GitHub Environments

### Configure GitHub Environments

1. Navigate to repository **Settings** → **Environments**
2. Create two environments: `development` and `production`

### Development Environment

**Configuration**:
- **Deployment branches**: `develop` only
- **Environment secrets**: Dev-specific secrets
- **Protection rules**: None (auto-deploy)

**Secrets**:
```
AZURE_CREDENTIALS_DEV
RESOURCE_GROUP_DEV
KEY_VAULT_NAME_DEV
SENTINEL_WORKSPACE_ID_DEV
```

### Production Environment

**Configuration**:
- **Deployment branches**: `main` only
- **Required reviewers**: Add 2+ approvers
- **Wait timer**: 5 minutes (optional)
- **Environment secrets**: Prod-specific secrets

**Secrets**:
```
AZURE_CREDENTIALS_PROD
RESOURCE_GROUP_PROD
KEY_VAULT_NAME_PROD
SENTINEL_WORKSPACE_ID_PROD
```

**Protection Rules**:
```yaml
Required reviewers: 
  - security-team
  - ops-team
Prevent self-review: true
```

## Deployment Workflows

### Dev Deployment Workflow

**File**: `.github/workflows/cd-dev.yml`

```yaml
name: Deploy to Dev

on:
  push:
    branches: [develop]
  workflow_dispatch:

env:
  AZURE_LOCATION: eastus

jobs:
  deploy-dev:
    runs-on: ubuntu-latest
    environment: development
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS_DEV }}
      
      - name: Deploy Infrastructure
        uses: azure/arm-deploy@v1
        with:
          resourceGroupName: ${{ secrets.RESOURCE_GROUP_DEV }}
          template: ./infrastructure/bicep/main.bicep
          parameters: ./infrastructure/parameters/dev.parameters.json
          deploymentName: 'dev-${{ github.run_number }}'
      
      - name: Deploy Logic Apps
        uses: azure/webapps-deploy@v2
        with:
          app-name: la-sentinel-dev
          package: ./logic-apps
      
      - name: Run Smoke Tests
        run: |
          # Add smoke tests here
          echo "Running smoke tests..."
      
      - name: Notify Team
        if: always()
        run: |
          echo "Deployment to Dev completed"
```

### Prod Deployment Workflow

**File**: `.github/workflows/cd-prod.yml`

```yaml
name: Deploy to Production

on:
  push:
    branches: [main]
  workflow_dispatch:

env:
  AZURE_LOCATION: eastus

jobs:
  deploy-prod:
    runs-on: ubuntu-latest
    environment: production  # Requires approval
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Create Release Tag
        run: |
          VERSION="v$(date +%Y%m%d)-${{ github.run_number }}"
          git tag $VERSION
          git push origin $VERSION
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS_PROD }}
      
      - name: Deploy Infrastructure
        uses: azure/arm-deploy@v1
        with:
          resourceGroupName: ${{ secrets.RESOURCE_GROUP_PROD }}
          template: ./infrastructure/bicep/main.bicep
          parameters: ./infrastructure/parameters/prod.parameters.json
          deploymentName: 'prod-${{ github.run_number }}'
      
      - name: Deploy Logic Apps
        uses: azure/webapps-deploy@v2
        with:
          app-name: la-sentinel-prod
          package: ./logic-apps
      
      - name: Health Check
        run: |
          # Verify deployment health
          echo "Running health checks..."
      
      - name: Notify Stakeholders
        if: always()
        run: |
          echo "Production deployment completed"
```

## Environment-Specific Configuration

### Logic App Configuration

Use app settings to manage environment-specific values:

**Dev App Settings**:
```json
{
  "ENVIRONMENT": "development",
  "SENTINEL_WORKSPACE_ID": "dev-workspace-id",
  "LOG_LEVEL": "Debug",
  "ENABLE_DETAILED_LOGGING": "true",
  "ALERT_EMAIL": "dev-team@company.com"
}
```

**Prod App Settings**:
```json
{
  "ENVIRONMENT": "production",
  "SENTINEL_WORKSPACE_ID": "prod-workspace-id",
  "LOG_LEVEL": "Information",
  "ENABLE_DETAILED_LOGGING": "false",
  "ALERT_EMAIL": "ops-team@company.com"
}
```

### Connection Configuration

Manage connections separately per environment:

```bicep
// Dev connections
resource sentinelConnectionDev 'Microsoft.Web/connections@2016-06-01' = if (environment == 'dev') {
  name: 'azuresentinel-dev'
  location: location
  properties: {
    api: {
      id: '/subscriptions/${subscription().subscriptionId}/providers/Microsoft.Web/locations/${location}/managedApis/azuresentinel'
    }
    parameterValues: {
      token: reference(keyVaultDev).secretUri
    }
  }
}

// Prod connections  
resource sentinelConnectionProd 'Microsoft.Web/connections@2016-06-01' = if (environment == 'prod') {
  name: 'azuresentinel-prod'
  location: location
  properties: {
    api: {
      id: '/subscriptions/${subscription().subscriptionId}/providers/Microsoft.Web/locations/${location}/managedApis/azuresentinel'
    }
    parameterValues: {
      token: reference(keyVaultProd).secretUri
    }
  }
}
```

## Promotion Strategy

### Feature Development Flow

```
1. Developer creates feature branch from develop
   └─> feature/add-incident-enrichment

2. Development and testing
   └─> Commits to feature branch

3. Pull Request to develop
   └─> CI runs validation
   └─> Code review
   └─> Merge to develop

4. Auto-deploy to Dev
   └─> Integration testing
   └─> QA validation

5. Pull Request to main (when ready for prod)
   └─> CI runs validation
   └─> Security review
   └─> Merge to main

6. Deploy to Prod (with approval)
   └─> Manual approval required
   └─> Deployment with health checks
   └─> Production monitoring
```

### Configuration Promotion

```bash
# Validate in Dev
az deployment group validate \
  --resource-group rg-sentinel-dev \
  --template-file main.bicep \
  --parameters dev.parameters.json

# Test in Dev
# ... run tests ...

# Deploy to Prod (same template, different parameters)
az deployment group create \
  --resource-group rg-sentinel-prod \
  --template-file main.bicep \
  --parameters prod.parameters.json
```

## Environment Parity

### Maintaining Parity

**Infrastructure as Code**: 
- Use same Bicep templates
- Different parameter files
- Consistent resource naming

**Configuration Management**:
- Store configs in Key Vault
- Environment-specific values
- Validate configurations in CI

**Testing**:
- Same test suites
- Environment-specific test data
- Smoke tests in all environments

### Differences Between Environments

**Acceptable Differences**:
- SKU/sizing (dev smaller, prod larger)
- High availability (dev disabled, prod enabled)
- Backup retention (dev 7 days, prod 30 days)
- Monitoring verbosity (dev verbose, prod optimized)

**Must Be Identical**:
- Application code
- Logic App workflows
- Integration patterns
- Security configurations

## Scaling Considerations

### Dev Environment Sizing

```bicep
resource appServicePlanDev 'Microsoft.Web/serverfarms@2022-03-01' = {
  name: appServicePlanName
  location: location
  sku: {
    name: 'WS1'  // Workflow Standard 1
    tier: 'WorkflowStandard'
    capacity: 1
  }
  properties: {
    maximumElasticWorkerCount: 3
  }
}
```

### Prod Environment Sizing

```bicep
resource appServicePlanProd 'Microsoft.Web/serverfarms@2022-03-01' = {
  name: appServicePlanName
  location: location
  sku: {
    name: 'WS2'  // Workflow Standard 2
    tier: 'WorkflowStandard'
    capacity: 2  // Minimum instances for HA
  }
  properties: {
    maximumElasticWorkerCount: 10
    zoneRedundant: true  // High availability
  }
}
```

## Cost Management

### Dev Environment

**Cost Optimization**:
- Use smaller SKUs
- Disable auto-scaling
- Reduce retention periods
- Shutdown during off-hours (if applicable)

```bash
# Stop dev resources after hours
az functionapp stop --name la-sentinel-dev --resource-group rg-sentinel-dev

# Start in the morning
az functionapp start --name la-sentinel-dev --resource-group rg-sentinel-dev
```

### Budget Alerts

```bicep
resource budgetDev 'Microsoft.Consumption/budgets@2021-10-01' = {
  name: 'budget-sentinel-dev'
  properties: {
    category: 'Cost'
    amount: 500
    timeGrain: 'Monthly'
    timePeriod: {
      startDate: '2024-01-01'
    }
    notifications: {
      Actual_80: {
        enabled: true
        operator: 'GreaterThan'
        threshold: 80
        contactEmails: ['devteam@company.com']
      }
    }
  }
}
```

## Testing Strategy

### Dev Testing

```yaml
- name: Dev Integration Tests
  run: |
    # Test against dev environment
    npm run test:integration -- --env=dev
```

### Pre-Prod Validation

```yaml
- name: Pre-Production Tests
  run: |
    # Comprehensive testing before prod
    npm run test:e2e -- --env=staging
    npm run test:performance
    npm run test:security
```

## Disaster Recovery

### Dev Environment
- Backup frequency: Daily
- Retention: 7 days
- Recovery Time Objective (RTO): 4 hours
- Recovery Point Objective (RPO): 24 hours

### Prod Environment
- Backup frequency: Hourly
- Retention: 30 days
- Recovery Time Objective (RTO): 1 hour
- Recovery Point Objective (RPO): 1 hour
- Geo-redundancy: Enabled

## Best Practices

1. **Keep Environments Similar**: Use same code, different configs
2. **Automate Deployments**: No manual deployments to prod
3. **Test in Dev First**: Always validate in dev before prod
4. **Use Feature Flags**: Control feature rollout per environment
5. **Monitor Both Environments**: Different alerting thresholds
6. **Document Differences**: Clearly document why environments differ
7. **Regular Validation**: Verify environment parity regularly
8. **Cost Awareness**: Monitor and optimize costs per environment

## Troubleshooting

### Environment Mismatch Issues

**Issue**: Works in dev, fails in prod

**Solutions**:
- Compare app settings
- Verify connection strings
- Check resource permissions
- Review SKU limitations
- Validate network access

### Deployment Conflicts

**Issue**: Concurrent deployments to same environment

**Solution**:
```yaml
concurrency:
  group: deploy-${{ github.event.inputs.environment }}
  cancel-in-progress: false
```

## References

- [Azure Logic Apps Environments](https://docs.microsoft.com/azure/logic-apps/)
- [GitHub Environments](https://docs.github.com/actions/deployment/targeting-different-environments)
- [Azure Resource Manager Templates](https://docs.microsoft.com/azure/azure-resource-manager/templates/)
