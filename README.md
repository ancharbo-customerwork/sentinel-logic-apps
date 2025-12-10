# Sentinel Logic Apps - CI/CD Best Practices

This repository demonstrates best practices for deploying and managing Azure Logic Apps (Standard) for Microsoft Sentinel using GitHub Actions.

## 📚 Documentation

- [CI/CD Pipeline Structure](docs/cicd-pipeline-structure.md) - Recommended approach for structuring CI/CD pipelines
- [Security Best Practices](docs/security-best-practices.md) - Securely managing Azure credentials and Sentinel API keys
- [Multi-Environment Deployments](docs/multi-environment-deployment.md) - Handling Dev and Prod environments
- [Deploying Multiple Workflows](docs/multiple-workflows-deployment.md) - Deploy multiple workflows within a Standard plan
- [Monitoring and Observability](docs/monitoring.md) - Implement monitoring for deployments
- [Rollback Strategies](docs/rollback-strategies.md) - Rollback strategies for failed deployments

## 🏗️ Repository Structure

```
.
├── .github/
│   └── workflows/           # GitHub Actions workflows
│       ├── ci.yml          # Continuous Integration
│       ├── cd-dev.yml      # Deploy to Dev
│       ├── cd-prod.yml     # Deploy to Prod
│       └── rollback.yml    # Rollback workflow
├── docs/                   # Documentation
├── logic-apps/             # Logic App definitions
│   ├── incident-enrichment/
│   ├── threat-investigation/
│   └── automated-response/
├── infrastructure/         # IaC templates
│   ├── bicep/             # Bicep templates
│   └── parameters/        # Environment-specific parameters
└── scripts/               # Helper scripts
```

## 🚀 Quick Start

### Prerequisites

- Azure subscription with Microsoft Sentinel enabled
- GitHub repository with Actions enabled
- Azure CLI installed locally (for initial setup)

### Setup Instructions

1. **Clone the repository**
   ```bash
   git clone https://github.com/ancharbo-customerwork/sentinel-logic-apps.git
   cd sentinel-logic-apps
   ```

2. **Configure Azure credentials**
   - Follow the [Security Best Practices](docs/security-best-practices.md) guide
   - Set up required GitHub secrets

3. **Deploy infrastructure**
   ```bash
   az deployment group create \
     --resource-group <your-rg> \
     --template-file infrastructure/bicep/main.bicep \
     --parameters infrastructure/parameters/dev.parameters.json
   ```

4. **Deploy Logic Apps**
   - Push changes to trigger the CI/CD pipeline
   - Review deployment in GitHub Actions

## 🔐 Security

All sensitive credentials are managed using:
- **GitHub Secrets** for CI/CD credentials
- **Azure Key Vault** for application secrets
- **Managed Identities** for Azure service authentication

See [Security Best Practices](docs/security-best-practices.md) for details.

## 🌍 Environments

This repository supports multiple deployment environments:
- **Dev**: Automatic deployment on push to `develop` branch
- **Prod**: Manual approval required, triggered by pushing to `main` branch

## 📊 Monitoring

Deployments are monitored using:
- Azure Application Insights
- Azure Monitor alerts
- GitHub Actions notifications

## 🔄 Rollback

Multiple rollback strategies are available:
- Automated rollback on deployment failure
- Manual rollback using GitHub Actions workflow
- Version-tagged deployments for point-in-time recovery

## 🤝 Contributing

Please read [CONTRIBUTING.md](CONTRIBUTING.md) for details on our development process and how to submit pull requests.

## 📝 License

This project is licensed under the MIT License - see the LICENSE file for details.

## 📞 Support

For issues and questions:
- Open an issue in this repository
- Refer to the [documentation](docs/)
