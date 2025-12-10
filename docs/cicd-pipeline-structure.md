# CI/CD Pipeline Structure

This document outlines the recommended approach for structuring CI/CD pipelines for Sentinel Logic App deployments using GitHub Actions.

## Pipeline Overview

Our CI/CD strategy implements a comprehensive workflow that includes:

1. **Continuous Integration (CI)** - Validate and test changes
2. **Continuous Deployment (CD)** - Deploy to environments
3. **Monitoring** - Track deployment health
4. **Rollback** - Recover from failures

## Pipeline Architecture

```
┌─────────────────┐
│   Code Change   │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│   CI Pipeline   │ ◄── Validation, Linting, Testing
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  CD - Dev Env   │ ◄── Auto-deploy to Dev
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│ Manual Approval │ ◄── Required for Prod
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  CD - Prod Env  │ ◄── Deploy to Production
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│   Monitoring    │ ◄── Health checks & alerts
└─────────────────┘
```

## Workflow Structure

### 1. Continuous Integration (CI)

**File**: `.github/workflows/ci.yml`

**Purpose**: Validate all changes before deployment

**Triggers**:
- Pull requests to `develop` or `main` branches
- Push to feature branches

**Steps**:
```yaml
1. Checkout code
2. Validate Logic App definitions
3. Lint workflow files
4. Validate Bicep/ARM templates
5. Run security scans
6. Check for secrets in code
7. Generate artifact for deployment
```

**Benefits**:
- Early detection of errors
- Consistent code quality
- Security validation
- Fast feedback loop

### 2. Continuous Deployment - Dev

**File**: `.github/workflows/cd-dev.yml`

**Purpose**: Automatically deploy to Dev environment

**Triggers**:
- Push to `develop` branch (after CI passes)
- Manual trigger via workflow_dispatch

**Steps**:
```yaml
1. Checkout code
2. Download build artifacts
3. Login to Azure
4. Deploy infrastructure (Bicep)
5. Deploy Logic Apps
6. Run smoke tests
7. Update Application Insights
8. Notify team (Slack/Teams)
```

**Features**:
- Automatic deployment
- Infrastructure as Code
- Smoke testing
- Deployment notifications

### 3. Continuous Deployment - Prod

**File**: `.github/workflows/cd-prod.yml`

**Purpose**: Deploy to Production with safeguards

**Triggers**:
- Push to `main` branch (after CI passes)
- Manual trigger with approval

**Steps**:
```yaml
1. Manual approval gate
2. Checkout code
3. Download build artifacts
4. Create deployment tag
5. Login to Azure
6. Blue-Green deployment preparation
7. Deploy infrastructure (Bicep)
8. Deploy Logic Apps
9. Run integration tests
10. Health checks
11. Traffic switch (if Blue-Green)
12. Update monitoring dashboards
13. Notify stakeholders
```

**Safeguards**:
- Manual approval required
- Deployment tagging for rollback
- Blue-Green deployment option
- Comprehensive testing
- Health validation before completion

### 4. Rollback Workflow

**File**: `.github/workflows/rollback.yml`

**Purpose**: Quick recovery from failed deployments

**Triggers**:
- Manual workflow dispatch
- Automatic trigger on deployment failure (configurable)

**Steps**:
```yaml
1. Identify rollback target (tag/version)
2. Approval gate (for manual rollback)
3. Login to Azure
4. Deploy previous version
5. Verify rollback success
6. Update monitoring
7. Notify team
```

## Best Practices

### Branching Strategy

```
main (production)
  └── develop (development)
        └── feature/* (feature branches)
```

- **Feature branches**: Development work, CI runs on PR
- **Develop branch**: Integration, auto-deploy to Dev
- **Main branch**: Production, requires approval for deployment

### Environment Strategy

| Environment | Branch | Deployment | Approval |
|------------|---------|-----------|----------|
| Dev | develop | Automatic | No |
| Prod | main | Automatic | Yes |

### Artifact Management

1. **Build once, deploy many**: Create artifacts in CI, reuse in CD
2. **Version tagging**: Tag each production deployment
3. **Artifact retention**: Keep artifacts for 90 days minimum
4. **Naming convention**: `logicapp-{version}-{timestamp}.zip`

### Deployment Strategies

#### Standard Deployment
- Direct deployment
- Downtime during deployment
- Fastest method
- Suitable for Dev

#### Blue-Green Deployment
- Zero-downtime deployment
- Two identical environments
- Traffic switch after validation
- Recommended for Production

#### Canary Deployment
- Gradual rollout
- Route small percentage to new version
- Monitor and increase traffic
- Advanced production strategy

## Pipeline Configuration

### Required GitHub Secrets

```
AZURE_CREDENTIALS        # Service Principal for authentication
AZURE_SUBSCRIPTION_ID    # Azure subscription ID
KEY_VAULT_NAME          # Azure Key Vault name
SENTINEL_WORKSPACE_ID   # Log Analytics workspace ID
```

### Environment Variables

```yaml
env:
  AZURE_LOCATION: eastus
  RESOURCE_GROUP_DEV: rg-sentinel-logicapps-dev
  RESOURCE_GROUP_PROD: rg-sentinel-logicapps-prod
  LOGIC_APP_NAME: la-sentinel-standard
```

### Reusable Workflows

Create reusable workflow components:

```yaml
# .github/workflows/deploy-logic-app.yml
name: Deploy Logic App (Reusable)

on:
  workflow_call:
    inputs:
      environment:
        required: true
        type: string
      resource-group:
        required: true
        type: string
```

Benefits:
- DRY principle
- Consistency across environments
- Easier maintenance
- Centralized updates

## Workflow Optimization

### Concurrency Control

```yaml
concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true
```

### Caching

```yaml
- uses: actions/cache@v3
  with:
    path: ~/.npm
    key: ${{ runner.os }}-node-${{ hashFiles('**/package-lock.json') }}
```

### Matrix Builds

For deploying multiple Logic Apps:

```yaml
strategy:
  matrix:
    logic-app: [incident-enrichment, threat-investigation, automated-response]
  max-parallel: 3
```

## Monitoring Integration

### Deployment Metrics

Track:
- Deployment duration
- Success/failure rate
- Rollback frequency
- Time to rollback

### GitHub Actions Insights

- Use GitHub Actions built-in analytics
- Export metrics to Azure Monitor
- Create custom dashboards

### Alerting

Configure alerts for:
- Deployment failures
- Exceeded deployment time
- Rollback triggers
- Security scan failures

## Security Considerations

1. **Least Privilege**: Service Principals with minimal required permissions
2. **Secret Rotation**: Rotate credentials regularly
3. **Audit Logging**: Enable audit logs for all deployments
4. **Branch Protection**: Require PR reviews, status checks
5. **Environment Secrets**: Use environment-specific secrets

## Troubleshooting

### Common Issues

**Issue**: Deployment timeout
- **Solution**: Increase timeout, check Azure service health

**Issue**: Authentication failure
- **Solution**: Verify AZURE_CREDENTIALS, check SP expiration

**Issue**: Resource conflicts
- **Solution**: Implement proper concurrency control

**Issue**: Failed health checks
- **Solution**: Review Application Insights, check dependencies

## References

- [GitHub Actions Documentation](https://docs.github.com/actions)
- [Azure Logic Apps Deployment](https://docs.microsoft.com/azure/logic-apps/)
- [Bicep Documentation](https://docs.microsoft.com/azure/azure-resource-manager/bicep/)
