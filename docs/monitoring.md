# Monitoring and Observability

This document explains how to implement comprehensive monitoring for Sentinel Logic App deployments.

## Monitoring Strategy

### Multi-Layer Monitoring Approach

```
┌──────────────────────────────────────┐
│     Application Layer                │
│  • Logic App execution metrics       │
│  • Workflow performance               │
│  • Action success/failure rates       │
└──────────────┬───────────────────────┘
               │
┌──────────────▼───────────────────────┐
│     Infrastructure Layer              │
│  • App Service Plan metrics           │
│  • Storage performance                │
│  • Network latency                    │
└──────────────┬───────────────────────┘
               │
┌──────────────▼───────────────────────┐
│     Integration Layer                 │
│  • Sentinel API response times        │
│  • Connection health                  │
│  • External dependencies              │
└──────────────┬───────────────────────┘
               │
┌──────────────▼───────────────────────┐
│     Business Layer                    │
│  • Incident processing SLAs           │
│  • Alert response times               │
│  • Playbook effectiveness             │
└───────────────────────────────────────┘
```

## Azure Application Insights Integration

### Enable Application Insights

**Bicep Configuration**:

```bicep
resource applicationInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: appInsightsName
  location: location
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: logAnalyticsWorkspace.id
    IngestionMode: 'LogAnalytics'
    RetentionInDays: 90
    DisableIpMasking: false
    DisableLocalAuth: false
  }
  tags: tags
}

resource logicApp 'Microsoft.Web/sites@2022-03-01' = {
  name: logicAppName
  location: location
  kind: 'functionapp,workflowapp'
  properties: {
    siteConfig: {
      appSettings: [
        {
          name: 'APPINSIGHTS_INSTRUMENTATIONKEY'
          value: applicationInsights.properties.InstrumentationKey
        }
        {
          name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
          value: applicationInsights.properties.ConnectionString
        }
        {
          name: 'ApplicationInsightsAgent_EXTENSION_VERSION'
          value: '~3'
        }
      ]
    }
  }
}
```

### Custom Telemetry

Add custom tracking in workflows:

```json
{
  "type": "Compose",
  "inputs": {
    "telemetry": {
      "workflowName": "@{workflow().name}",
      "runId": "@{workflow().run.name}",
      "timestamp": "@{utcNow()}",
      "incident": {
        "id": "@{triggerBody()?['IncidentId']}",
        "severity": "@{triggerBody()?['Severity']}",
        "status": "@{triggerBody()?['Status']}"
      },
      "performance": {
        "startTime": "@{workflow().run.startTime}",
        "duration": "@{workflow().run.duration}"
      }
    }
  },
  "runAfter": {}
}
```

## Key Metrics to Monitor

### Logic App Metrics

#### Execution Metrics

```kusto
// Total workflow runs
requests
| where cloud_RoleName == "la-sentinel-prod"
| summarize TotalRuns = count() by bin(timestamp, 1h)
| render timechart

// Success rate
requests
| where cloud_RoleName == "la-sentinel-prod"
| summarize 
    Total = count(),
    Successful = countif(success == true),
    Failed = countif(success == false)
| extend SuccessRate = round(Successful * 100.0 / Total, 2)

// Workflow duration
requests
| where cloud_RoleName == "la-sentinel-prod"
| extend WorkflowName = tostring(customDimensions.workflowName)
| summarize 
    AvgDuration = avg(duration),
    P50 = percentile(duration, 50),
    P95 = percentile(duration, 95),
    P99 = percentile(duration, 99)
    by WorkflowName
```

#### Action-Level Metrics

```kusto
// Action success/failure
traces
| where cloud_RoleName == "la-sentinel-prod"
| where message has "ActionCompleted" or message has "ActionFailed"
| extend ActionName = tostring(customDimensions.actionName)
| extend Status = tostring(customDimensions.status)
| summarize 
    Total = count(),
    Succeeded = countif(Status == "Succeeded"),
    Failed = countif(Status == "Failed")
    by ActionName
| extend FailureRate = round(Failed * 100.0 / Total, 2)
| order by FailureRate desc
```

### Infrastructure Metrics

**App Service Plan**:
- CPU Percentage
- Memory Percentage
- Instance Count
- HTTP Queue Length

**Storage Account**:
- Transaction count
- Latency
- Availability
- Capacity used

### Integration Metrics

```kusto
// Sentinel API response times
dependencies
| where cloud_RoleName == "la-sentinel-prod"
| where type == "HTTP"
| where target contains "management.azure.com"
| extend API = extract(@"Microsoft\.SecurityInsights/(\w+)", 1, data)
| summarize 
    AvgResponseTime = avg(duration),
    P95ResponseTime = percentile(duration, 95),
    CallCount = count()
    by API
| order by AvgResponseTime desc
```

## Dashboards

### Azure Dashboard Configuration

**Bicep Template**:

```bicep
resource dashboard 'Microsoft.Portal/dashboards@2020-09-01-preview' = {
  name: 'dashboard-sentinel-logicapps'
  location: location
  properties: {
    lenses: [
      {
        order: 0
        parts: [
          {
            position: {
              x: 0
              y: 0
              colSpan: 6
              rowSpan: 4
            }
            metadata: {
              type: 'Extension/HubsExtension/PartType/MonitorChartPart'
              settings: {
                content: {
                  chartId: 'workflow-runs'
                  metrics: [
                    {
                      resourceMetadata: {
                        id: logicApp.id
                      }
                      name: 'RunsSucceeded'
                      aggregationType: 'Total'
                    }
                    {
                      resourceMetadata: {
                        id: logicApp.id
                      }
                      name: 'RunsFailed'
                      aggregationType: 'Total'
                    }
                  ]
                }
              }
            }
          }
          {
            position: {
              x: 6
              y: 0
              colSpan: 6
              rowSpan: 4
            }
            metadata: {
              type: 'Extension/HubsExtension/PartType/MonitorChartPart'
              settings: {
                content: {
                  chartId: 'workflow-duration'
                  metrics: [
                    {
                      resourceMetadata: {
                        id: logicApp.id
                      }
                      name: 'RunLatency'
                      aggregationType: 'Average'
                    }
                  ]
                }
              }
            }
          }
        ]
      }
    ]
  }
}
```

### Workbook Templates

**Performance Analysis Workbook**:

```json
{
  "version": "Notebook/1.0",
  "items": [
    {
      "type": 1,
      "content": {
        "json": "## Logic Apps Performance Dashboard\n\nMonitor workflow execution, performance, and errors."
      },
      "name": "text - 0"
    },
    {
      "type": 3,
      "content": {
        "version": "KqlItem/1.0",
        "query": "requests\n| where cloud_RoleName == \"la-sentinel-prod\"\n| summarize \n    TotalRuns = count(),\n    SuccessRate = round(countif(success == true) * 100.0 / count(), 2),\n    AvgDuration = round(avg(duration), 2),\n    P95Duration = round(percentile(duration, 95), 2)\n    by bin(timestamp, 1h)\n| render timechart",
        "size": 0,
        "title": "Workflow Execution Overview",
        "timeContext": {
          "durationMs": 86400000
        },
        "queryType": 0,
        "resourceType": "microsoft.insights/components"
      },
      "name": "query - 1"
    }
  ]
}
```

## Alerting

### Alert Rules

#### High Failure Rate Alert

```bicep
resource failureRateAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'alert-high-failure-rate'
  location: 'global'
  properties: {
    description: 'Alert when workflow failure rate exceeds 10%'
    severity: 2
    enabled: true
    scopes: [logicApp.id]
    evaluationFrequency: 'PT5M'
    windowSize: 'PT15M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.MultipleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'Failed Runs'
          metricName: 'RunsFailed'
          metricNamespace: 'Microsoft.Web/sites'
          operator: 'GreaterThan'
          threshold: 5
          timeAggregation: 'Total'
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

#### Long Running Workflow Alert

```bicep
resource longRunningAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'alert-long-running-workflow'
  location: 'global'
  properties: {
    description: 'Alert when workflow duration exceeds threshold'
    severity: 3
    enabled: true
    scopes: [logicApp.id]
    evaluationFrequency: 'PT5M'
    windowSize: 'PT15M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.MultipleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'Run Latency'
          metricName: 'RunLatency'
          metricNamespace: 'Microsoft.Web/sites'
          operator: 'GreaterThan'
          threshold: 300000  // 5 minutes in milliseconds
          timeAggregation: 'Average'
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

#### Resource Exhaustion Alert

```bicep
resource cpuAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'alert-high-cpu'
  location: 'global'
  properties: {
    description: 'Alert when CPU usage exceeds 80%'
    severity: 2
    enabled: true
    scopes: [appServicePlan.id]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'CPU Percentage'
          metricName: 'CpuPercentage'
          operator: 'GreaterThan'
          threshold: 80
          timeAggregation: 'Average'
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

### Action Groups

```bicep
resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'ag-sentinel-logicapps'
  location: 'global'
  properties: {
    groupShortName: 'SentinelLA'
    enabled: true
    emailReceivers: [
      {
        name: 'OpsTeam'
        emailAddress: 'ops-team@company.com'
        useCommonAlertSchema: true
      }
    ]
    webhookReceivers: [
      {
        name: 'TeamsWebhook'
        serviceUri: 'https://outlook.office.com/webhook/...'
        useCommonAlertSchema: true
      }
    ]
    azureFunctionReceivers: [
      {
        name: 'AutoRemediation'
        functionAppResourceId: remediationFunction.id
        functionName: 'HandleAlert'
        httpTriggerUrl: 'https://func-remediation.azurewebsites.net/api/HandleAlert'
        useCommonAlertSchema: true
      }
    ]
  }
}
```

## Deployment Monitoring

### GitHub Actions Integration

**Workflow with Monitoring**:

```yaml
name: Deploy with Monitoring

on:
  push:
    branches: [main]

jobs:
  deploy:
    runs-on: ubuntu-latest
    environment: production
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Azure Login
        uses: azure/login@v1
        with:
          creds: ${{ secrets.AZURE_CREDENTIALS }}
      
      - name: Deploy Logic Apps
        id: deploy
        uses: azure/webapps-deploy@v2
        with:
          app-name: la-sentinel-prod
          package: ./logic-apps
      
      - name: Post-Deployment Health Check
        run: |
          echo "Waiting for deployment to stabilize..."
          sleep 60
          
          # Check workflow health
          az logicapp workflow list \
            --name la-sentinel-prod \
            --resource-group ${{ secrets.RESOURCE_GROUP }} \
            --query "[?properties.state=='Enabled'].name" \
            -o tsv | wc -l
      
      - name: Create Deployment Annotation
        uses: azure/appinsights-deployment-marker@v1
        with:
          app-insights-resource-id: ${{ secrets.APP_INSIGHTS_ID }}
          release-name: ${{ github.sha }}
          release-version: ${{ github.run_number }}
      
      - name: Send Deployment Metrics
        run: |
          # Send custom metrics to Application Insights
          az rest --method POST \
            --uri "https://dc.services.visualstudio.com/v2/track" \
            --headers "Content-Type=application/json" \
            --body '{
              "name": "Microsoft.ApplicationInsights.Event",
              "time": "'$(date -u +%Y-%m-%dT%H:%M:%S.%3NZ)'",
              "iKey": "${{ secrets.APP_INSIGHTS_IKEY }}",
              "data": {
                "baseType": "EventData",
                "baseData": {
                  "name": "Deployment",
                  "properties": {
                    "version": "${{ github.sha }}",
                    "environment": "production",
                    "status": "success"
                  }
                }
              }
            }'
```

### Deployment Markers

Visualize deployments in Application Insights:

```bash
# Create annotation
az rest --method PUT \
  --uri "https://management.azure.com/subscriptions/{subscriptionId}/resourceGroups/{resourceGroup}/providers/microsoft.insights/components/{aiName}/Annotations?api-version=2015-05-01" \
  --body '{
    "AnnotationName": "Deployment",
    "EventTime": "'$(date -u +%Y-%m-%dT%H:%M:%SZ)'",
    "Category": "Deployment",
    "Properties": "{\"ReleaseName\":\"v1.2.3\",\"BuildNumber\":\"123\"}"
  }'
```

## Synthetic Monitoring

### Availability Tests

```bicep
resource availabilityTest 'Microsoft.Insights/webtests@2022-06-15' = {
  name: 'webtest-logicapp-health'
  location: location
  tags: {
    'hidden-link:${applicationInsights.id}': 'Resource'
  }
  properties: {
    SyntheticMonitorId: 'logicapp-health'
    Name: 'Logic App Health Check'
    Enabled: true
    Frequency: 300  // 5 minutes
    Timeout: 60
    Kind: 'standard'
    Locations: [
      {
        Id: 'us-va-ash-azr'  // US East
      }
      {
        Id: 'us-ca-sjc-azr'  // US West
      }
      {
        Id: 'emea-nl-ams-azr'  // Europe
      }
    ]
    Configuration: {
      WebTest: '<WebTest Name="Logic App Health" Enabled="True" Timeout="60" xmlns="http://microsoft.com/schemas/VisualStudio/TeamTest/2010"><Items><Request Method="GET" Version="1.1" Url="https://la-sentinel-prod.azurewebsites.net/api/health" /></Items></WebTest>'
    }
  }
}
```

### Heartbeat Monitoring

Create a heartbeat workflow:

```json
{
  "definition": {
    "$schema": "https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#",
    "triggers": {
      "Recurrence": {
        "type": "Recurrence",
        "recurrence": {
          "frequency": "Minute",
          "interval": 5
        }
      }
    },
    "actions": {
      "Send_Heartbeat": {
        "type": "Http",
        "inputs": {
          "method": "POST",
          "uri": "@parameters('MonitoringEndpoint')",
          "body": {
            "timestamp": "@utcNow()",
            "appName": "@parameters('LogicAppName')",
            "status": "healthy",
            "version": "@parameters('Version')"
          }
        }
      }
    }
  }
}
```

## Log Analytics Queries

### Useful Queries

**Query 1: Error Analysis**

```kusto
exceptions
| where cloud_RoleName == "la-sentinel-prod"
| extend WorkflowName = tostring(customDimensions.workflowName)
| extend ActionName = tostring(customDimensions.actionName)
| summarize ErrorCount = count() by WorkflowName, ActionName, type, outerMessage
| order by ErrorCount desc
```

**Query 2: Performance Trends**

```kusto
requests
| where cloud_RoleName == "la-sentinel-prod"
| extend WorkflowName = tostring(customDimensions.workflowName)
| summarize 
    AvgDuration = avg(duration),
    P95Duration = percentile(duration, 95)
    by bin(timestamp, 1h), WorkflowName
| render timechart
```

**Query 3: Dependency Health**

```kusto
dependencies
| where cloud_RoleName == "la-sentinel-prod"
| summarize 
    TotalCalls = count(),
    SuccessRate = round(countif(success == true) * 100.0 / count(), 2),
    AvgDuration = avg(duration)
    by target, type
| order by TotalCalls desc
```

**Query 4: Workflow Correlation**

```kusto
requests
| where cloud_RoleName == "la-sentinel-prod"
| extend WorkflowName = tostring(customDimensions.workflowName)
| join kind=inner (
    dependencies
    | extend WorkflowName = tostring(customDimensions.workflowName)
) on operation_Id
| project 
    timestamp,
    WorkflowName,
    WorkflowDuration = duration,
    DependencyName = target,
    DependencyDuration = duration1,
    Success = success and success1
```

## Cost Monitoring

### Cost Analysis Queries

```kusto
AzureDiagnostics
| where ResourceProvider == "MICROSOFT.WEB"
| where Category == "FunctionAppLogs"
| extend Costs = todouble(customDimensions.ExecutionCost)
| summarize TotalCost = sum(Costs) by bin(TimeGenerated, 1d)
| render timechart
```

### Budget Alerts

```bicep
resource budget 'Microsoft.Consumption/budgets@2021-10-01' = {
  name: 'budget-sentinel-logicapps'
  properties: {
    category: 'Cost'
    amount: 1000
    timeGrain: 'Monthly'
    timePeriod: {
      startDate: '2024-01-01'
    }
    filter: {
      dimensions: {
        name: 'ResourceGroupName'
        operator: 'In'
        values: ['rg-sentinel-logicapps-prod']
      }
    }
    notifications: {
      Actual_80: {
        enabled: true
        operator: 'GreaterThan'
        threshold: 80
        contactEmails: ['finance@company.com']
        contactRoles: ['Owner', 'Contributor']
        thresholdType: 'Actual'
      }
      Forecast_100: {
        enabled: true
        operator: 'GreaterThan'
        threshold: 100
        contactEmails: ['finance@company.com']
        contactRoles: ['Owner']
        thresholdType: 'Forecasted'
      }
    }
  }
}
```

## Troubleshooting Guide

### Common Monitoring Issues

**Issue**: Missing telemetry data

**Solutions**:
1. Verify Application Insights connection string
2. Check sampling settings
3. Review ingestion limits
4. Validate instrumentation key

**Issue**: High latency in metrics

**Solutions**:
1. Increase sampling rate
2. Optimize query performance
3. Use pre-aggregated metrics
4. Implement caching

## Best Practices

1. **Use structured logging**: Include context in all log messages
2. **Set appropriate retention**: Balance cost and compliance
3. **Configure sampling**: Reduce costs while maintaining visibility
4. **Create actionable alerts**: Avoid alert fatigue
5. **Build comprehensive dashboards**: One view for all critical metrics
6. **Monitor dependencies**: Track external API health
7. **Track business metrics**: Not just technical metrics
8. **Regular review**: Update queries and alerts based on patterns
9. **Document runbooks**: Link alerts to remediation steps
10. **Test monitoring**: Verify alerts trigger correctly

## References

- [Application Insights for Logic Apps](https://docs.microsoft.com/azure/logic-apps/monitor-logic-apps-log-analytics)
- [Azure Monitor Best Practices](https://docs.microsoft.com/azure/azure-monitor/best-practices)
- [KQL Query Language](https://docs.microsoft.com/azure/data-explorer/kusto/query/)
- [Azure Dashboards](https://docs.microsoft.com/azure/azure-portal/azure-portal-dashboards)
