# Infrastructure

This directory contains Infrastructure as Code (IaC) templates for deploying Sentinel Logic Apps infrastructure.

## Structure

```
infrastructure/
├── bicep/                  # Bicep templates
│   └── main.bicep         # Main infrastructure template
└── parameters/            # Environment-specific parameters
    ├── dev.parameters.json    # Development environment
    └── prod.parameters.json   # Production environment
```

## Deployment

### Prerequisites

- Azure CLI installed
- Bicep CLI installed (`az bicep install`)
- Appropriate Azure permissions

### Deploy to Development

```bash
az deployment group create \
  --resource-group rg-sentinel-logicapps-dev \
  --template-file bicep/main.bicep \
  --parameters parameters/dev.parameters.json
```

### Deploy to Production

```bash
az deployment group create \
  --resource-group rg-sentinel-logicapps-prod \
  --template-file bicep/main.bicep \
  --parameters parameters/prod.parameters.json
```

## Resources Created

The Bicep template creates the following Azure resources:

1. **Storage Account** - For Logic App state and artifacts
2. **Application Insights** - For monitoring and telemetry
3. **App Service Plan** - Hosting plan for Logic Apps (Workflow Standard)
4. **Key Vault** - Secure storage for secrets
5. **Logic App (Standard)** - The Logic App service instance

## Parameters

### Required Parameters

- `environment` - Environment name (dev/prod)
- `location` - Azure region
- `logicAppName` - Name for the Logic App
- `appServicePlanName` - Name for the App Service Plan
- `storageAccountName` - Globally unique storage account name
- `keyVaultName` - Name for Key Vault
- `appInsightsName` - Name for Application Insights
- `logAnalyticsWorkspaceId` - ID of Log Analytics workspace

### Optional Parameters

- `sku` - App Service Plan SKU (WS1, WS2, WS3) - Default: WS1
- `enableHighAvailability` - Enable zone redundancy - Default: false
- `minInstances` - Minimum instance count - Default: 1
- `maxInstances` - Maximum instance count - Default: 3
- `tags` - Resource tags

## Customization

### Modify Parameters

Update the parameter files with your specific values:

1. Open `parameters/dev.parameters.json` or `parameters/prod.parameters.json`
2. Update the parameter values
3. Ensure `storageAccountName` is globally unique
4. Update `logAnalyticsWorkspaceId` with your workspace ID

### Example Parameter Update

```json
{
  "parameters": {
    "storageAccountName": {
      "value": "stmyuniquestorage001"
    },
    "logAnalyticsWorkspaceId": {
      "value": "/subscriptions/xxx/resourceGroups/xxx/providers/Microsoft.OperationalInsights/workspaces/xxx"
    }
  }
}
```

## Validation

Validate templates before deployment:

```bash
# Build Bicep template
az bicep build --file bicep/main.bicep

# Lint Bicep template
az bicep lint --file bicep/main.bicep

# Validate deployment (what-if)
az deployment group what-if \
  --resource-group rg-sentinel-logicapps-dev \
  --template-file bicep/main.bicep \
  --parameters parameters/dev.parameters.json
```

## Outputs

The template provides the following outputs:

- `logicAppName` - Name of the deployed Logic App
- `logicAppId` - Resource ID of the Logic App
- `logicAppPrincipalId` - Managed Identity principal ID
- `appServicePlanId` - App Service Plan resource ID
- `storageAccountName` - Storage account name
- `keyVaultName` - Key Vault name
- `applicationInsightsId` - Application Insights resource ID
- `applicationInsightsInstrumentationKey` - Instrumentation key

## Security

### Managed Identity

The Logic App is configured with a system-assigned managed identity. This identity is automatically granted:

- **Key Vault**: Get and List secrets permissions

### Network Security

By default, resources are configured to:
- Allow Azure services bypass
- Require HTTPS/TLS 1.2
- Public access allowed (can be restricted post-deployment)

### Recommendations

For production environments:
1. Enable private endpoints
2. Configure network restrictions
3. Enable Azure Defender
4. Configure diagnostic settings
5. Enable soft delete on Key Vault

## Troubleshooting

### Common Issues

**Issue**: Storage account name already taken
- **Solution**: Use a unique name in parameters file

**Issue**: Missing Log Analytics workspace
- **Solution**: Create workspace first or use existing workspace ID

**Issue**: Insufficient permissions
- **Solution**: Ensure you have Contributor role on the resource group

### Validation Errors

Run the validation script:
```bash
../../scripts/validate.sh
```

## References

- [Bicep Documentation](https://docs.microsoft.com/azure/azure-resource-manager/bicep/)
- [Logic Apps Standard](https://docs.microsoft.com/azure/logic-apps/single-tenant-overview-compare)
- [Azure Resource Manager](https://docs.microsoft.com/azure/azure-resource-manager/)
