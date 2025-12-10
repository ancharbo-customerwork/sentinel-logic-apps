#!/bin/bash

# Validation script for Sentinel Logic Apps
# Validates all JSON files, Bicep templates, and workflows

set -e

echo "🔍 Sentinel Logic Apps - Validation Script"
echo "=========================================="
echo ""

ERRORS=0

# Color codes
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Validate JSON files
echo "📄 Validating JSON files..."
echo ""

JSON_FILES=$(find . -name "*.json" -not -path "*/node_modules/*" -not -path "*/.git/*" -not -path "*/bin/*" -not -path "*/obj/*")

for file in $JSON_FILES; do
    echo -n "  Checking $file... "
    if jq empty "$file" 2>/dev/null; then
        echo -e "${GREEN}✅${NC}"
    else
        echo -e "${RED}❌ Invalid JSON${NC}"
        ERRORS=$((ERRORS + 1))
    fi
done

echo ""

# Validate Bicep templates
echo "🏗️  Validating Bicep templates..."
echo ""

if command -v az &> /dev/null; then
    # Check if Bicep is installed
    if ! az bicep version &> /dev/null; then
        echo -e "${YELLOW}⚠️  Bicep not installed, installing...${NC}"
        az bicep install
    fi
    
    BICEP_FILES=$(find infrastructure/bicep -name "*.bicep" 2>/dev/null || echo "")
    
    if [ -n "$BICEP_FILES" ]; then
        for file in $BICEP_FILES; do
            echo -n "  Building $file... "
            if az bicep build --file "$file" --outfile /dev/null 2>/dev/null; then
                echo -e "${GREEN}✅${NC}"
            else
                echo -e "${RED}❌ Build failed${NC}"
                ERRORS=$((ERRORS + 1))
            fi
            
            # Lint
            echo -n "  Linting $file... "
            if az bicep lint --file "$file" 2>&1 | grep -q "0 Warning(s)"; then
                echo -e "${GREEN}✅${NC}"
            else
                echo -e "${YELLOW}⚠️  Has warnings${NC}"
            fi
        done
    else
        echo "  No Bicep files found"
    fi
else
    echo -e "${YELLOW}⚠️  Azure CLI not installed, skipping Bicep validation${NC}"
fi

echo ""

# Validate Logic App workflows
echo "🔄 Validating Logic App workflows..."
echo ""

WORKFLOW_FILES=$(find logic-apps -name "workflow.json" 2>/dev/null || echo "")

if [ -n "$WORKFLOW_FILES" ]; then
    for file in $WORKFLOW_FILES; do
        echo -n "  Checking $file... "
        
        # Validate JSON structure
        if ! jq empty "$file" 2>/dev/null; then
            echo -e "${RED}❌ Invalid JSON${NC}"
            ERRORS=$((ERRORS + 1))
            continue
        fi
        
        # Check for required fields
        if jq -e '.definition.triggers' "$file" >/dev/null 2>&1 && \
           jq -e '.definition.actions' "$file" >/dev/null 2>&1; then
            echo -e "${GREEN}✅${NC}"
        else
            echo -e "${RED}❌ Missing required fields (triggers/actions)${NC}"
            ERRORS=$((ERRORS + 1))
        fi
    done
else
    echo "  No workflow files found"
fi

echo ""

# Check for secrets
echo "🔒 Checking for secrets..."
echo ""

SECRET_PATTERNS=(
    "password"
    "secret"
    "key"
    "token"
    "credential"
)

for pattern in "${SECRET_PATTERNS[@]}"; do
    # Search in files, excluding certain directories and filtering expected references
    MATCHES=$(git grep -i "$pattern" -- '*.json' '*.bicep' '*.yml' '*.yaml' \
        ':!.git' ':!node_modules' ':!*.md' 2>/dev/null | \
        grep -v "secrets\." | \
        grep -v "@description.*[Kk]ey.*[Vv]ault" | \
        grep -v "keyVault" | \
        grep -v "\${{ secrets\." || echo "")
    
    if [ -n "$MATCHES" ]; then
        echo -e "${YELLOW}⚠️  Found potential hardcoded secrets matching '$pattern':${NC}"
        echo "$MATCHES" | head -5
        echo ""
    fi
done

echo ""

# Summary
echo "📊 Validation Summary"
echo "===================="
echo ""

if [ $ERRORS -eq 0 ]; then
    echo -e "${GREEN}✅ All validations passed!${NC}"
    exit 0
else
    echo -e "${RED}❌ Found $ERRORS error(s)${NC}"
    exit 1
fi
