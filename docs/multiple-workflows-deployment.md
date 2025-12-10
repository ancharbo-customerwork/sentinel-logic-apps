# Deploying Multiple Workflows in Standard Plan

This document explains how to deploy multiple Logic App workflows within a single Standard plan, including best practices and optimization strategies.

## Overview

Azure Logic Apps Standard plan allows hosting multiple workflows within a single Logic App resource, providing:

- **Cost Efficiency**: Share infrastructure across workflows
- **Simplified Management**: Single deployment unit
- **Resource Sharing**: Common connections and configurations
- **Better Performance**: Optimized resource utilization

## Architecture

### Single Logic App with Multiple Workflows

```
┌──────────────────────────────────────────┐
│   Logic App Standard (la-sentinel-prod)  │
├──────────────────────────────────────────┤
│  Workflow 1: incident-enrichment         │
│  Workflow 2: threat-investigation        │
│  Workflow 3: automated-response          │
│  Workflow 4: alert-triage                │
│  Workflow 5: playbook-execution          │
├──────────────────────────────────────────┤
│  Shared Resources:                       │
│  • App Service Plan (WS2)                │
│  • Storage Account                       │
│  • Application Insights                  │
│  • Managed Connections                   │
└──────────────────────────────────────────┘
```

## Project Structure

### Recommended Directory Layout

```
logic-apps/
├── incident-enrichment/
│   ├── workflow.json
│   └── parameters.json
├── threat-investigation/
│   ├── workflow.json
│   └── parameters.json
├── automated-response/
│   ├── workflow.json
│   └── parameters.json
├── alert-triage/
│   ├── workflow.json
│   └── parameters.json
├── playbook-execution/
│   ├── workflow.json
│   └── parameters.json
├── connections.json          # Shared connections
├── host.json                 # Runtime configuration
├── local.settings.json       # Local development settings
└── .funcignore              # Files to exclude from deployment
```

### Workflow Definition Example

**File**: `logic-apps/incident-enrichment/workflow.json`

```json
{
  "definition": {
    "$schema": "https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#",
    "actions": {
      "Get_Incident": {
        "type": "ApiConnection",
        "inputs": {
          "host": {
            "connection": {
              "referenceName": "azuresentinel"
            }
          },
          "method": "get",
          "path": "/Incidents/@{triggerBody()?['IncidentId']}"
        }
      },
      "Enrich_With_ThreatIntel": {
        "type": "ApiConnection",
        "inputs": {
          "host": {
            "connection": {
              "referenceName": "threatintelligence"
            }
          },
          "method": "post",
          "path": "/indicators/query",
          "body": {
            "query": "@{outputs('Get_Incident')?['body']?['properties']?['title']}"
          }
        },
        "runAfter": {
          "Get_Incident": ["Succeeded"]
        }
      },
      "Update_Incident": {
        "type": "ApiConnection",
        "inputs": {
          "host": {
            "connection": {
              "referenceName": "azuresentinel"
            }
          },
          "method": "put",
          "path": "/Incidents/@{triggerBody()?['IncidentId']}",
          "body": {
            "properties": {
              "severity": "@{outputs('Enrich_With_ThreatIntel')?['body']?['severity']}",
              "description": "@{concat(triggerBody()?['Description'], '\n\nThreat Intel: ', outputs('Enrich_With_ThreatIntel')?['body']?['description'])}"
            }
          }
        },
        "runAfter": {
          "Enrich_With_ThreatIntel": ["Succeeded"]
        }
      }
    },
    "triggers": {
      "When_Incident_Created": {
        "type": "ApiConnectionWebhook",
        "inputs": {
          "host": {
            "connection": {
              "referenceName": "azuresentinel"
            }
          },
          "path": "/subscribe/incidents"
        }
      }
    }
  },
  "kind": "Stateful"
}
```

## Deployment Strategies

### Strategy 1: Deploy All Workflows Together (Recommended)

**Benefits**:
- Atomic deployments
- Consistent versioning
- Simplified rollback

**GitHub Actions Workflow**:

```yaml
name: Deploy All Workflows

on:
  push:
    branches: [main]
    paths:
      - 'logic-apps/**'
  workflow_dispatch:

jobs:
  deploy-all-workflows:
    runs-on: ubuntu-latest
    environment: production
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS }}
      
      - name: Deploy Logic App (All Workflows)
        uses: azure/functions-action@v1
        with:
          app-name: la-sentinel-prod
          package: ./logic-apps
      
      - name: Verify All Workflows
        run: |
          az logicapp show \
            --name la-sentinel-prod \
            --resource-group ${{ secrets.RESOURCE_GROUP }} \
            --query "{workflows: workflows}" \
            --output table
```

### Strategy 2: Deploy Workflows Individually

**Benefits**:
- Granular control
- Independent updates
- Reduced risk for changes

**GitHub Actions Workflow**:

```yaml
name: Deploy Individual Workflow

on:
  workflow_dispatch:
    inputs:
      workflow-name:
        description: 'Workflow to deploy'
        required: true
        type: choice
        options:
          - incident-enrichment
          - threat-investigation
          - automated-response
          - alert-triage
          - playbook-execution

jobs:
  deploy-workflow:
    runs-on: ubuntu-latest
    environment: production
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS }}
      
      - name: Deploy Specific Workflow
        run: |
          az logicapp deployment source config-zip \
            --name la-sentinel-prod \
            --resource-group ${{ secrets.RESOURCE_GROUP }} \
            --src logic-apps/${{ github.event.inputs.workflow-name }}.zip
```

### Strategy 3: Parallel Deployment with Matrix

**Benefits**:
- Fast deployment
- Deploy multiple workflows simultaneously
- Efficient CI/CD

**GitHub Actions Workflow**:

```yaml
name: Deploy Workflows in Parallel

on:
  push:
    branches: [main]
  workflow_dispatch:

jobs:
  prepare:
    runs-on: ubuntu-latest
    outputs:
      workflows: ${{ steps.set-workflows.outputs.workflows }}
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Detect Changed Workflows
        id: set-workflows
        run: |
          # Detect which workflows changed
          WORKFLOWS='["incident-enrichment","threat-investigation","automated-response","alert-triage","playbook-execution"]'
          echo "workflows=$WORKFLOWS" >> $GITHUB_OUTPUT

  deploy:
    needs: prepare
    runs-on: ubuntu-latest
    environment: production
    strategy:
      matrix:
        workflow: ${{ fromJson(needs.prepare.outputs.workflows) }}
      max-parallel: 3  # Deploy 3 at a time
      fail-fast: false  # Continue even if one fails
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS }}
      
      - name: Deploy ${{ matrix.workflow }}
        run: |
          echo "Deploying workflow: ${{ matrix.workflow }}"
          # Deploy specific workflow
          az logicapp workflow create \
            --name la-sentinel-prod \
            --resource-group ${{ secrets.RESOURCE_GROUP }} \
            --workflow-name ${{ matrix.workflow }} \
            --definition @logic-apps/${{ matrix.workflow }}/workflow.json
      
      - name: Verify ${{ matrix.workflow }}
        run: |
          az logicapp workflow show \
            --name la-sentinel-prod \
            --resource-group ${{ secrets.RESOURCE_GROUP }} \
            --workflow-name ${{ matrix.workflow }}
```

## Shared Resources

### Connections Configuration

**File**: `logic-apps/connections.json`

```json
{
  "managedApiConnections": {
    "azuresentinel": {
      "api": {
        "id": "/subscriptions/{subscriptionId}/providers/Microsoft.Web/locations/{location}/managedApis/azuresentinel"
      },
      "connection": {
        "id": "/subscriptions/{subscriptionId}/resourceGroups/{resourceGroup}/providers/Microsoft.Web/connections/azuresentinel"
      },
      "connectionRuntimeUrl": "{connectionRuntimeUrl}",
      "authentication": {
        "type": "ManagedServiceIdentity"
      }
    },
    "threatintelligence": {
      "api": {
        "id": "/subscriptions/{subscriptionId}/providers/Microsoft.Web/locations/{location}/managedApis/threatintelligence"
      },
      "connection": {
        "id": "/subscriptions/{subscriptionId}/resourceGroups/{resourceGroup}/providers/Microsoft.Web/connections/threatintelligence"
      },
      "connectionRuntimeUrl": "{connectionRuntimeUrl}",
      "authentication": {
        "type": "ManagedServiceIdentity"
      }
    },
    "azureloganalyticsdatacollector": {
      "api": {
        "id": "/subscriptions/{subscriptionId}/providers/Microsoft.Web/locations/{location}/managedApis/azureloganalyticsdatacollector"
      },
      "connection": {
        "id": "/subscriptions/{subscriptionId}/resourceGroups/{resourceGroup}/providers/Microsoft.Web/connections/azureloganalyticsdatacollector"
      },
      "connectionRuntimeUrl": "{connectionRuntimeUrl}",
      "authentication": {
        "type": "ManagedServiceIdentity"
      }
    }
  }
}
```

### Host Configuration

**File**: `logic-apps/host.json`

```json
{
  "version": "2.0",
  "extensionBundle": {
    "id": "Microsoft.Azure.Functions.ExtensionBundle.Workflows",
    "version": "[1.*, 2.0.0)"
  },
  "extensions": {
    "workflow": {
      "settings": {
        "Runtime.Triggers.MaximumWaitingRuns": "100",
        "Runtime.FlowRunRetryableActionJobCallback.ActionJobExecutionTimeout": "00:10:00"
      }
    }
  },
  "logging": {
    "applicationInsights": {
      "samplingSettings": {
        "isEnabled": true,
        "maxTelemetryItemsPerSecond": 20
      }
    }
  }
}
```

## Performance Optimization

### Resource Allocation

```bicep
resource appServicePlan 'Microsoft.Web/serverfarms@2022-03-01' = {
  name: 'asp-sentinel-multi-workflow'
  location: location
  sku: {
    name: 'WS2'  // Workflow Standard 2
    tier: 'WorkflowStandard'
    capacity: 3  // Scale based on workflow count
  }
  properties: {
    maximumElasticWorkerCount: 10
    reserved: true
  }
}
```

### Workflow-Specific Settings

Configure individual workflow limits:

```json
{
  "definition": {
    "$schema": "https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#",
    "parameters": {
      "maxConcurrentRuns": {
        "defaultValue": 25,
        "type": "Int"
      },
      "maxWaitingRuns": {
        "defaultValue": 100,
        "type": "Int"
      }
    }
  }
}
```

## Monitoring Multiple Workflows

### Application Insights Queries

**Query 1: Workflow Execution Summary**

```kusto
traces
| where cloud_RoleName == "la-sentinel-prod"
| where message has "WorkflowStarted" or message has "WorkflowCompleted"
| extend WorkflowName = tostring(customDimensions.workflowName)
| extend Status = tostring(customDimensions.status)
| summarize 
    TotalRuns = count(),
    SuccessfulRuns = countif(Status == "Succeeded"),
    FailedRuns = countif(Status == "Failed")
    by WorkflowName
| extend SuccessRate = round(SuccessfulRuns * 100.0 / TotalRuns, 2)
```

**Query 2: Per-Workflow Performance**

```kusto
requests
| where cloud_RoleName == "la-sentinel-prod"
| extend WorkflowName = tostring(customDimensions.workflowName)
| summarize 
    AvgDuration = avg(duration),
    P95Duration = percentile(duration, 95),
    MaxDuration = max(duration),
    RequestCount = count()
    by WorkflowName
| order by AvgDuration desc
```

### Workflow-Specific Alerts

```bicep
resource workflowFailureAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'alert-workflow-failures'
  location: 'global'
  properties: {
    description: 'Alert when workflow failure rate exceeds threshold'
    severity: 2
    enabled: true
    scopes: [logicApp.id]
    evaluationFrequency: 'PT5M'
    windowSize: 'PT15M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.MultipleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'Workflow Failures'
          metricName: 'RunsFailed'
          metricNamespace: 'Microsoft.Web/sites'
          operator: 'GreaterThan'
          threshold: 5
          timeAggregation: 'Total'
          dimensions: [
            {
              name: 'Workflow'
              operator: 'Include'
              values: ['*']
            }
          ]
        }
      ]
    }
    actions: [
      {
        actionGroupId: actionGroup.id
      }
    ]
  }
}
```

## Deployment Validation

### Pre-Deployment Checks

```yaml
- name: Validate All Workflows
  run: |
    for workflow in logic-apps/*/workflow.json; do
      echo "Validating $workflow"
      # Validate JSON syntax
      jq empty "$workflow" || exit 1
      
      # Validate schema
      az logicapp workflow validate \
        --definition @"$workflow" || exit 1
    done
```

### Post-Deployment Verification

```yaml
- name: Verify All Workflows Deployed
  run: |
    EXPECTED_WORKFLOWS=("incident-enrichment" "threat-investigation" "automated-response" "alert-triage" "playbook-execution")
    
    DEPLOYED_WORKFLOWS=$(az logicapp workflow list \
      --name la-sentinel-prod \
      --resource-group ${{ secrets.RESOURCE_GROUP }} \
      --query "[].name" -o tsv)
    
    for workflow in "${EXPECTED_WORKFLOWS[@]}"; do
      if ! echo "$DEPLOYED_WORKFLOWS" | grep -q "$workflow"; then
        echo "ERROR: Workflow $workflow not found"
        exit 1
      fi
    done
    
    echo "All workflows deployed successfully"
```

## Scaling Considerations

### Workflow Count vs. Performance

| Workflow Count | Recommended SKU | Min Instances | Max Instances |
|----------------|-----------------|---------------|---------------|
| 1-5 | WS1 | 1 | 3 |
| 6-15 | WS2 | 2 | 5 |
| 16-30 | WS2 | 3 | 10 |
| 30+ | WS3 or Multiple Apps | 4 | 20 |

### Auto-Scaling Rules

```bicep
resource autoscaleSettings 'Microsoft.Insights/autoscalesettings@2022-10-01' = {
  name: 'autoscale-sentinel-logicapp'
  location: location
  properties: {
    enabled: true
    targetResourceUri: appServicePlan.id
    profiles: [
      {
        name: 'Auto scale based on workflow runs'
        capacity: {
          minimum: '2'
          maximum: '10'
          default: '2'
        }
        rules: [
          {
            metricTrigger: {
              metricName: 'RunsStarted'
              metricResourceUri: logicApp.id
              timeGrain: 'PT1M'
              statistic: 'Average'
              timeWindow: 'PT5M'
              timeAggregation: 'Total'
              operator: 'GreaterThan'
              threshold: 100
            }
            scaleAction: {
              direction: 'Increase'
              type: 'ChangeCount'
              value: '1'
              cooldown: 'PT5M'
            }
          }
        ]
      }
    ]
  }
}
```

## Best Practices

### Workflow Organization

1. **Group by Domain**: Related workflows in same Logic App
2. **Shared Dependencies**: Workflows using same connections
3. **Similar SLAs**: Group workflows with similar performance requirements
4. **Size Limit**: Max 20-30 workflows per Logic App for manageability

### Naming Conventions

```
Workflow: {domain}-{action}-{version}
Example: incident-enrichment-v1
         threat-investigation-v2
         automated-response-v1
```

### Version Management

```json
{
  "definition": {
    "parameters": {
      "workflowVersion": {
        "defaultValue": "1.0.0",
        "type": "String"
      }
    }
  }
}
```

### Resource Limits

Be aware of platform limits:
- Max workflows per Logic App: 200 (soft limit)
- Recommended: 20-30 for performance
- Storage account limit: 500 TB
- Concurrent runs: Based on SKU

## Troubleshooting

### Issue: Workflow Not Deploying

**Check**:
```bash
# View deployment logs
az logicapp deployment list \
  --name la-sentinel-prod \
  --resource-group rg-sentinel-prod

# Check workflow status
az logicapp workflow show \
  --name la-sentinel-prod \
  --resource-group rg-sentinel-prod \
  --workflow-name incident-enrichment
```

### Issue: Performance Degradation

**Solutions**:
- Scale up SKU
- Increase instances
- Optimize workflow definitions
- Split into multiple Logic Apps

### Issue: Connection Failures

**Check**:
```bash
# Verify connections
az logicapp connection list \
  --resource-group rg-sentinel-prod

# Test connection
az logicapp connection test \
  --name azuresentinel \
  --resource-group rg-sentinel-prod
```

## References

- [Logic Apps Standard Overview](https://docs.microsoft.com/azure/logic-apps/single-tenant-overview-compare)
- [Workflow Limits and Configuration](https://docs.microsoft.com/azure/logic-apps/logic-apps-limits-and-config)
- [Best Practices for Logic Apps](https://docs.microsoft.com/azure/logic-apps/best-practices-workflow-design)
