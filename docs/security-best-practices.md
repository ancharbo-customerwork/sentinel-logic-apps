# Security Best Practices

This document outlines best practices for securely managing Azure credentials and Sentinel API keys in GitHub Actions.

## Security Principles

1. **Least Privilege Access**: Grant minimum required permissions
2. **Defense in Depth**: Multiple layers of security
3. **Secrets Management**: Never commit secrets to code
4. **Credential Rotation**: Regular rotation of all credentials
5. **Audit Trail**: Maintain comprehensive audit logs

## Authentication Methods

### 1. Service Principal with Federated Credentials (RECOMMENDED)

**Why**: No secrets to manage, most secure option

**Setup**:

```bash
# Create Azure AD App Registration
az ad app create --display-name "GitHub-Actions-Sentinel-LogicApps"

# Create Service Principal
az ad sp create --id <app-id>

# Configure federated credentials
az ad app federated-credential create \
  --id <app-id> \
  --parameters '{
    "name": "github-actions-federated",
    "issuer": "https://token.actions.githubusercontent.com",
    "subject": "repo:ancharbo-customerwork/sentinel-logic-apps:ref:refs/heads/main",
    "audiences": ["api://AzureADTokenExchange"]
  }'

# Assign required permissions
az role assignment create \
  --assignee <sp-object-id> \
  --role "Logic App Contributor" \
  --scope /subscriptions/{subscription-id}/resourceGroups/{rg-name}
```

**GitHub Workflow Usage**:

```yaml
- name: Azure Login
  uses: azure/login@v1
  with:
    client-id: ${{ secrets.AZURE_CLIENT_ID }}
    tenant-id: ${{ secrets.AZURE_TENANT_ID }}
    subscription-id: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
```

**Required GitHub Secrets**:
- `AZURE_CLIENT_ID`
- `AZURE_TENANT_ID`
- `AZURE_SUBSCRIPTION_ID`

### 2. Service Principal with Secret (Alternative)

**When to use**: When federated credentials are not available

**Setup**:

```bash
# Create Service Principal with secret
az ad sp create-for-rbac \
  --name "github-sentinel-logicapps" \
  --role "Logic App Contributor" \
  --scopes /subscriptions/{subscription-id}/resourceGroups/{rg-name} \
  --sdk-auth

# Output (save to AZURE_CREDENTIALS secret):
{
  "clientId": "<client-id>",
  "clientSecret": "<client-secret>",
  "subscriptionId": "<subscription-id>",
  "tenantId": "<tenant-id>",
  "activeDirectoryEndpointUrl": "https://login.microsoftonline.com",
  "resourceManagerEndpointUrl": "https://management.azure.com/",
  "activeDirectoryGraphResourceId": "https://graph.windows.net/",
  "sqlManagementEndpointUrl": "https://management.core.windows.net:8443/",
  "galleryEndpointUrl": "https://gallery.azure.com/",
  "managementEndpointUrl": "https://management.core.windows.net/"
}
```

**Rotation Schedule**: Every 90 days

## GitHub Secrets Management

### Required Secrets

#### Azure Authentication
```
AZURE_CREDENTIALS          # Service Principal JSON (if using secret auth)
AZURE_CLIENT_ID           # Client ID (for federated)
AZURE_TENANT_ID           # Tenant ID
AZURE_SUBSCRIPTION_ID     # Subscription ID
```

#### Azure Resources
```
KEY_VAULT_NAME            # Azure Key Vault name
SENTINEL_WORKSPACE_ID     # Log Analytics workspace ID
SENTINEL_WORKSPACE_KEY    # Log Analytics workspace key (from Key Vault)
RESOURCE_GROUP_DEV        # Dev resource group
RESOURCE_GROUP_PROD       # Prod resource group
```

#### Application Secrets (stored in Key Vault, reference only)
```
API_KEYS                  # Sentinel API keys
CONNECTION_STRINGS        # Database connections
SERVICE_BUS_CONNECTION   # Service Bus connection strings
```

### Environment Secrets

Use GitHub Environment secrets for environment-specific configuration:

**Dev Environment**:
```yaml
name: Deploy to Dev
environment: development
```

**Prod Environment**:
```yaml
name: Deploy to Prod
environment: production
```

Configure in: `Settings > Environments > [Environment Name] > Secrets`

### Secret Naming Conventions

```
{SERVICE}_{ENVIRONMENT}_{SECRET_TYPE}

Examples:
- AZURE_DEV_CLIENT_ID
- AZURE_PROD_SUBSCRIPTION_ID
- SENTINEL_DEV_WORKSPACE_ID
- KEYVAULT_PROD_NAME
```

## Azure Key Vault Integration

### Architecture

```
GitHub Actions
    ├── Authenticate with Service Principal
    ├── Access Key Vault
    │   ├── Retrieve API keys
    │   ├── Retrieve connection strings
    │   └── Retrieve certificates
    └── Deploy Logic Apps with secrets
```

### Key Vault Setup

```bash
# Create Key Vault
az keyvault create \
  --name kv-sentinel-la-prod \
  --resource-group rg-sentinel-logicapps-prod \
  --location eastus \
  --enable-rbac-authorization true

# Grant Service Principal access
az role assignment create \
  --assignee <sp-object-id> \
  --role "Key Vault Secrets User" \
  --scope /subscriptions/{sub-id}/resourceGroups/{rg}/providers/Microsoft.KeyVault/vaults/{kv-name}

# Add secrets
az keyvault secret set \
  --vault-name kv-sentinel-la-prod \
  --name "SentinelApiKey" \
  --value "<your-api-key>"
```

### Retrieving Secrets in Workflow

```yaml
- name: Get secrets from Key Vault
  uses: azure/get-keyvault-secrets@v1
  with:
    keyvault: ${{ secrets.KEY_VAULT_NAME }}
    secrets: |
      SentinelApiKey
      ServiceBusConnection
      StorageAccountKey
  id: keyvault

- name: Deploy Logic App
  uses: azure/logicapp-deploy@v1
  with:
    app-settings: |
      SENTINEL_API_KEY=${{ steps.keyvault.outputs.SentinelApiKey }}
      SERVICE_BUS_CONNECTION=${{ steps.keyvault.outputs.ServiceBusConnection }}
```

## Managed Identities

### System-Assigned Managed Identity

**Best for**: Individual Logic Apps

**Setup**:

```bicep
resource logicApp 'Microsoft.Web/sites@2022-03-01' = {
  name: logicAppName
  location: location
  kind: 'functionapp,workflowapp'
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    // ... other properties
  }
}

// Grant permissions
resource keyVaultAccessPolicy 'Microsoft.KeyVault/vaults/accessPolicies@2022-07-01' = {
  name: '${keyVaultName}/add'
  properties: {
    accessPolicies: [
      {
        tenantId: subscription().tenantId
        objectId: logicApp.identity.principalId
        permissions: {
          secrets: ['get', 'list']
        }
      }
    ]
  }
}
```

### User-Assigned Managed Identity

**Best for**: Multiple Logic Apps sharing identity

**Setup**:

```bicep
resource managedIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-sentinel-logicapps'
  location: location
}

resource logicApp 'Microsoft.Web/sites@2022-03-01' = {
  name: logicAppName
  location: location
  kind: 'functionapp,workflowapp'
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${managedIdentity.id}': {}
    }
  }
}
```

## Sentinel API Authentication

### Using Managed Identity (Recommended)

```json
{
  "type": "ManagedServiceIdentity",
  "identity": {
    "type": "SystemAssigned"
  },
  "audience": "https://management.azure.com/"
}
```

### HTTP Action with Managed Identity

```json
{
  "type": "Http",
  "inputs": {
    "method": "GET",
    "uri": "https://management.azure.com/subscriptions/{subscriptionId}/resourceGroups/{resourceGroup}/providers/Microsoft.OperationalInsights/workspaces/{workspaceName}/providers/Microsoft.SecurityInsights/incidents?api-version=2023-02-01",
    "authentication": {
      "type": "ManagedServiceIdentity",
      "audience": "https://management.azure.com/"
    }
  }
}
```

## Secret Scanning

### Enable GitHub Secret Scanning

1. Navigate to repository Settings
2. Security & analysis
3. Enable "Secret scanning"
4. Enable "Push protection"

### Pre-commit Hooks

Use tools like `git-secrets` or `detect-secrets`:

```bash
# Install git-secrets
brew install git-secrets  # macOS
apt-get install git-secrets  # Ubuntu

# Configure
cd /path/to/repo
git secrets --install
git secrets --register-aws
git secrets --register-azure
```

### CI Secret Scanning

Add to `.github/workflows/ci.yml`:

```yaml
- name: Secret Scanning
  uses: trufflesecurity/trufflehog@main
  with:
    path: ./
    base: ${{ github.event.repository.default_branch }}
    head: HEAD
```

## Network Security

### Private Endpoints

```bicep
resource privateEndpoint 'Microsoft.Network/privateEndpoints@2022-07-01' = {
  name: 'pe-logicapp'
  location: location
  properties: {
    subnet: {
      id: subnetId
    }
    privateLinkServiceConnections: [
      {
        name: 'logicapp-connection'
        properties: {
          privateLinkServiceId: logicApp.id
          groupIds: ['sites']
        }
      }
    ]
  }
}
```

### IP Restrictions

```bicep
resource logicApp 'Microsoft.Web/sites@2022-03-01' = {
  name: logicAppName
  properties: {
    siteConfig: {
      ipSecurityRestrictions: [
        {
          ipAddress: '20.0.0.0/24'  // GitHub Actions IP range
          action: 'Allow'
          name: 'GitHub Actions'
          priority: 100
        }
      ]
    }
  }
}
```

## Audit and Compliance

### Enable Azure Activity Logs

```bash
az monitor diagnostic-settings create \
  --name "logicapp-audit" \
  --resource <logicapp-resource-id> \
  --workspace <workspace-id> \
  --logs '[{"category": "WorkflowRuntime", "enabled": true}]'
```

### GitHub Actions Audit

- Review workflow runs regularly
- Monitor secret access patterns
- Enable required reviewers for production
- Use CODEOWNERS for sensitive files

### Compliance Checks

```yaml
- name: Azure Policy Compliance
  run: |
    az policy state list \
      --resource-group ${{ secrets.RESOURCE_GROUP_PROD }} \
      --filter "complianceState eq 'NonCompliant'"
```

## Security Checklist

- [ ] Use federated credentials or rotate secrets every 90 days
- [ ] Store all secrets in Azure Key Vault
- [ ] Enable managed identities for Logic Apps
- [ ] Configure network restrictions (private endpoints/IP allowlist)
- [ ] Enable secret scanning in GitHub
- [ ] Use environment-specific secrets
- [ ] Implement least privilege access
- [ ] Enable audit logging
- [ ] Configure branch protection rules
- [ ] Require code reviews for sensitive changes
- [ ] Use environment protection rules for production
- [ ] Rotate API keys regularly
- [ ] Monitor security alerts
- [ ] Scan for vulnerabilities in dependencies
- [ ] Use secure communication (HTTPS/TLS)

## Incident Response

### Compromised Secret

1. **Immediate Actions**:
   ```bash
   # Revoke the secret
   az ad sp credential reset --id <sp-id>
   
   # Rotate Key Vault secrets
   az keyvault secret set --vault-name <kv-name> --name <secret-name> --value <new-value>
   ```

2. **Investigation**:
   - Review audit logs
   - Check GitHub Actions logs
   - Review Azure Activity logs

3. **Update**:
   - Update GitHub secrets
   - Update deployment workflows
   - Test authentication

4. **Post-Incident**:
   - Document the incident
   - Update runbooks
   - Improve detection

## References

- [Azure Security Best Practices](https://docs.microsoft.com/azure/security/)
- [GitHub Actions Security](https://docs.github.com/actions/security-guides)
- [Azure Key Vault Best Practices](https://docs.microsoft.com/azure/key-vault/general/best-practices)
- [Managed Identities](https://docs.microsoft.com/azure/active-directory/managed-identities-azure-resources/)
