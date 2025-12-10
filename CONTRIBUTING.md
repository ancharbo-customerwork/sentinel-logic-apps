# Contributing to Sentinel Logic Apps

Thank you for your interest in contributing to this project! This document provides guidelines and best practices for contributing.

## 🎯 Development Workflow

### 1. Fork and Clone

```bash
# Fork the repository on GitHub, then clone your fork
git clone https://github.com/YOUR-USERNAME/sentinel-logic-apps.git
cd sentinel-logic-apps
```

### 2. Create a Feature Branch

```bash
git checkout -b feature/your-feature-name
```

Branch naming conventions:
- `feature/` - New features
- `fix/` - Bug fixes
- `docs/` - Documentation updates
- `refactor/` - Code refactoring

### 3. Make Changes

Follow the coding standards and best practices outlined below.

### 4. Test Your Changes

```bash
# Validate JSON files
find . -name "*.json" -not -path "*/node_modules/*" | xargs -I {} jq empty {}

# Validate Bicep templates
az bicep build --file infrastructure/bicep/main.bicep

# Run any tests (if applicable)
npm test
```

### 5. Commit Your Changes

Use conventional commit messages:

```bash
git commit -m "feat: add new incident enrichment workflow"
git commit -m "fix: correct API endpoint in threat investigation"
git commit -m "docs: update deployment guide"
```

Commit message format:
- `feat:` - New feature
- `fix:` - Bug fix
- `docs:` - Documentation only
- `style:` - Code style changes (formatting)
- `refactor:` - Code refactoring
- `test:` - Adding tests
- `chore:` - Maintenance tasks

### 6. Push and Create Pull Request

```bash
git push origin feature/your-feature-name
```

Then create a Pull Request on GitHub.

## 📋 Coding Standards

### Logic App Workflows

1. **Naming Conventions**:
   - Use kebab-case for workflow names: `incident-enrichment`
   - Use clear, descriptive action names
   - Prefix parameters with their type: `param`, `var`, etc.

2. **Structure**:
   - Keep workflows focused on a single responsibility
   - Use descriptive action names
   - Add comments for complex logic
   - Handle errors appropriately

3. **Error Handling**:
   ```json
   {
     "runAfter": {
       "Previous_Action": ["Failed", "TimedOut"]
     }
   }
   ```

### Bicep Templates

1. **Naming**:
   - Use camelCase for parameters and variables
   - Use kebab-case for resource names
   - Prefix resources by type: `la-`, `kv-`, `st-`

2. **Documentation**:
   - Add `@description` to all parameters
   - Use `@allowed` for constrained values
   - Document outputs

3. **Best Practices**:
   - Use parameters for environment-specific values
   - Set sensible defaults
   - Enable security features (HTTPS, TLS 1.2)
   - Use managed identities where possible

### JSON Files

- Use 2-space indentation
- Validate JSON syntax before committing
- Keep files under 1000 lines
- Use meaningful property names

## 🔒 Security Guidelines

### Secrets Management

**Never commit:**
- API keys
- Passwords
- Connection strings
- Service principal credentials
- Certificates

**Instead:**
- Use GitHub Secrets for CI/CD credentials
- Store application secrets in Azure Key Vault
- Reference secrets via managed identities
- Use parameter files for environment-specific values

### Security Scanning

All pull requests are automatically scanned for:
- Hardcoded secrets
- Vulnerable dependencies
- Security misconfigurations

## ✅ Pull Request Checklist

Before submitting a PR, ensure:

- [ ] Code follows project conventions
- [ ] JSON files are valid
- [ ] Bicep templates compile successfully
- [ ] No secrets or sensitive data committed
- [ ] Documentation updated (if needed)
- [ ] Commit messages follow convention
- [ ] PR description clearly explains changes
- [ ] Related issue linked (if applicable)

## 📝 Pull Request Template

```markdown
## Description
Brief description of changes

## Type of Change
- [ ] New feature
- [ ] Bug fix
- [ ] Documentation update
- [ ] Infrastructure change

## Testing
How have these changes been tested?

## Checklist
- [ ] Code follows project style
- [ ] Self-review completed
- [ ] Documentation updated
- [ ] No breaking changes (or documented)

## Related Issues
Fixes #(issue number)
```

## 🧪 Testing

### Local Testing

1. **Validate Templates**:
   ```bash
   az bicep build --file infrastructure/bicep/main.bicep
   ```

2. **Validate Workflows**:
   ```bash
   # Check JSON syntax
   jq empty logic-apps/*/workflow.json
   ```

3. **Deploy to Dev**:
   Test in development environment before production

### CI/CD Testing

- All PRs trigger automated CI pipeline
- Validates code quality and security
- Must pass before merging

## 🐛 Bug Reports

### Reporting Bugs

Use GitHub Issues with the bug report template:

**Title**: Brief, descriptive title

**Description**:
- What happened?
- What did you expect?
- Steps to reproduce
- Environment details
- Screenshots (if applicable)

## 💡 Feature Requests

### Proposing Features

Use GitHub Issues with the feature request template:

**Title**: Clear feature description

**Description**:
- Problem or use case
- Proposed solution
- Alternatives considered
- Additional context

## 📖 Documentation

### Documentation Standards

- Use Markdown format
- Include code examples
- Add diagrams where helpful
- Keep language clear and concise
- Update table of contents

### Documentation Structure

```
docs/
├── cicd-pipeline-structure.md
├── security-best-practices.md
├── multi-environment-deployment.md
├── multiple-workflows-deployment.md
├── monitoring.md
└── rollback-strategies.md
```

## 🤝 Code Review Process

### For Reviewers

- Check code quality and style
- Verify security best practices
- Test changes when possible
- Provide constructive feedback
- Approve or request changes

### For Contributors

- Respond to feedback promptly
- Make requested changes
- Re-request review after updates
- Be patient and respectful

## 📧 Communication

### Getting Help

- GitHub Issues for bugs and features
- GitHub Discussions for questions
- Pull Request comments for code-specific questions

### Community Guidelines

- Be respectful and inclusive
- Provide constructive feedback
- Help others learn and grow
- Follow the Code of Conduct

## 🎓 Learning Resources

- [Azure Logic Apps Documentation](https://docs.microsoft.com/azure/logic-apps/)
- [Microsoft Sentinel Documentation](https://docs.microsoft.com/azure/sentinel/)
- [Bicep Documentation](https://docs.microsoft.com/azure/azure-resource-manager/bicep/)
- [GitHub Actions Documentation](https://docs.github.com/actions)

## 📜 License

By contributing, you agree that your contributions will be licensed under the same license as this project (MIT License).

## 🙏 Recognition

Contributors will be recognized in:
- README.md contributors section
- Release notes
- Project documentation

Thank you for contributing! 🎉
