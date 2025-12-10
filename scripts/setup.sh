#!/bin/bash

# Setup script for Sentinel Logic Apps repository
# This script helps configure the initial Azure resources and GitHub secrets

set -e

echo "🚀 Sentinel Logic Apps - Setup Script"
echo "======================================"
echo ""

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Check prerequisites
echo "📋 Checking prerequisites..."

if ! command -v az &> /dev/null; then
    echo -e "${RED}❌ Azure CLI is not installed${NC}"
    echo "Please install from: https://docs.microsoft.com/cli/azure/install-azure-cli"
    exit 1
fi

if ! command -v gh &> /dev/null; then
    echo -e "${YELLOW}⚠️  GitHub CLI is not installed (optional but recommended)${NC}"
    echo "Install from: https://cli.github.com/"
fi

if ! command -v jq &> /dev/null; then
    echo -e "${YELLOW}⚠️  jq is not installed (optional but recommended)${NC}"
fi

echo -e "${GREEN}✅ Prerequisites check completed${NC}"
echo ""

# Login to Azure
echo "🔐 Azure Authentication"
echo "----------------------"
az account show &> /dev/null || az login

SUBSCRIPTION_ID=$(az account show --query id -o tsv)
TENANT_ID=$(az account show --query tenantId -o tsv)

echo "Current subscription: $(az account show --query name -o tsv)"
echo "Subscription ID: $SUBSCRIPTION_ID"
echo ""

# Prompt for environment
read -p "Which environment to setup? (dev/prod): " ENVIRONMENT
ENVIRONMENT=${ENVIRONMENT:-dev}

echo ""
echo "📝 Configuration"
echo "----------------"

# Resource names
read -p "Resource Group name [rg-sentinel-logicapps-$ENVIRONMENT]: " RG_NAME
RG_NAME=${RG_NAME:-rg-sentinel-logicapps-$ENVIRONMENT}

read -p "Azure region [eastus]: " LOCATION
LOCATION=${LOCATION:-eastus}

read -p "Service Principal name [sp-sentinel-logicapps-$ENVIRONMENT]: " SP_NAME
SP_NAME=${SP_NAME:-sp-sentinel-logicapps-$ENVIRONMENT}

echo ""
echo "Configuration summary:"
echo "  Environment: $ENVIRONMENT"
echo "  Resource Group: $RG_NAME"
echo "  Location: $LOCATION"
echo "  Service Principal: $SP_NAME"
echo ""

read -p "Proceed with setup? (yes/no): " CONFIRM
if [ "$CONFIRM" != "yes" ]; then
    echo "Setup cancelled."
    exit 0
fi

# Create resource group
echo ""
echo "📦 Creating Resource Group..."
az group create --name "$RG_NAME" --location "$LOCATION" || echo "Resource group may already exist"

# Create Service Principal with minimal permissions
echo ""
echo "🔑 Creating Service Principal..."
SP_OUTPUT=$(az ad sp create-for-rbac \
    --name "$SP_NAME" \
    --role "Logic App Contributor" \
    --scopes "/subscriptions/$SUBSCRIPTION_ID/resourceGroups/$RG_NAME" \
    --sdk-auth)

echo "$SP_OUTPUT" > "/tmp/sp-credentials-$ENVIRONMENT.json"
echo -e "${GREEN}✅ Service Principal created with Logic App Contributor role${NC}"
echo "Credentials saved to: /tmp/sp-credentials-$ENVIRONMENT.json"
echo ""

# Extract values
CLIENT_ID=$(echo "$SP_OUTPUT" | jq -r '.clientId')
CLIENT_SECRET=$(echo "$SP_OUTPUT" | jq -r '.clientSecret')

echo "Service Principal Details:"
echo "  Client ID: $CLIENT_ID"
echo "  Tenant ID: $TENANT_ID"
echo "  Subscription ID: $SUBSCRIPTION_ID"
echo ""

# Setup GitHub Secrets
echo "🔐 GitHub Secrets Setup"
echo "----------------------"
echo ""
echo "Please add the following secrets to your GitHub repository:"
echo "(Settings > Secrets and variables > Actions > New repository secret)"
echo ""

if [ "$ENVIRONMENT" == "dev" ]; then
    echo -e "${YELLOW}AZURE_CREDENTIALS_DEV${NC}"
    echo "Value: (contents of /tmp/sp-credentials-$ENVIRONMENT.json)"
    echo ""
    echo -e "${YELLOW}RESOURCE_GROUP_DEV${NC}"
    echo "Value: $RG_NAME"
    echo ""
    echo -e "${YELLOW}LOGIC_APP_NAME_DEV${NC}"
    echo "Value: la-sentinel-dev"
    echo ""
else
    echo -e "${YELLOW}AZURE_CREDENTIALS_PROD${NC}"
    echo "Value: (contents of /tmp/sp-credentials-$ENVIRONMENT.json)"
    echo ""
    echo -e "${YELLOW}RESOURCE_GROUP_PROD${NC}"
    echo "Value: $RG_NAME"
    echo ""
    echo -e "${YELLOW}LOGIC_APP_NAME_PROD${NC}"
    echo "Value: la-sentinel-prod"
    echo ""
fi

# Optionally use GitHub CLI to set secrets
if command -v gh &> /dev/null; then
    echo ""
    read -p "Do you want to use GitHub CLI to set secrets automatically? (yes/no): " USE_GH
    if [ "$USE_GH" == "yes" ]; then
        echo "Setting secrets via GitHub CLI..."
        
        if [ "$ENVIRONMENT" == "dev" ]; then
            gh secret set AZURE_CREDENTIALS_DEV < "/tmp/sp-credentials-$ENVIRONMENT.json"
            gh secret set RESOURCE_GROUP_DEV -b "$RG_NAME"
            gh secret set LOGIC_APP_NAME_DEV -b "la-sentinel-dev"
        else
            gh secret set AZURE_CREDENTIALS_PROD < "/tmp/sp-credentials-$ENVIRONMENT.json"
            gh secret set RESOURCE_GROUP_PROD -b "$RG_NAME"
            gh secret set LOGIC_APP_NAME_PROD -b "la-sentinel-prod"
        fi
        
        echo -e "${GREEN}✅ Secrets configured via GitHub CLI${NC}"
    fi
fi

echo ""
echo "📝 Next Steps"
echo "------------"
echo "1. Update infrastructure/parameters/$ENVIRONMENT.parameters.json with your values"
echo "2. Create a Log Analytics workspace if not exists"
echo "3. Update the logAnalyticsWorkspaceId in parameters file"
echo "4. Create GitHub environments (development/production) in repository settings"
echo "5. Test deployment by pushing to the appropriate branch"
echo ""
echo -e "${GREEN}✅ Setup completed!${NC}"
echo ""
echo "⚠️  Important: Securely store the credentials file and delete it after adding to GitHub:"
echo "    rm /tmp/sp-credentials-$ENVIRONMENT.json"
