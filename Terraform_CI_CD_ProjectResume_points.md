# Terraform CI/CD Project — Resume Highlights

## Key Contributions

1. **Automated Terraform CI/CD pipelines using GitHub Actions** to provision AWS infrastructure, integrating Terraform Format, Validate, TFLint, and Checkov for infrastructure code quality and security scanning.

2. **Implemented secure AWS authentication using GitHub OIDC and IAM roles**, eliminating static AWS access keys; configured an S3 remote Terraform backend with native state locking and approval-based deployment and destruction workflows.

3. **Integrated Infracost and Slack into Terraform workflows** to provide pull-request cost estimation, infrastructure change summaries, and automated notifications for CI, deployment, and destruction status.

4. **Automated Terraform infrastructure drift detection** through scheduled GitHub Actions runs using `terraform plan`, helping identify configuration changes made outside Terraform and notify the team for investigation.

## Relevant Technical Skills & ATS Keywords

- **Infrastructure as Code:** Terraform, AWS
- **CI/CD:** GitHub Actions, Terraform Automation
- **Code Quality & Security:** Terraform Format, Validate, TFLint, Checkov, DevSecOps
- **AWS Security:** OIDC, IAM Roles, S3 Remote Backend
- **State Management:** Terraform State Locking, Drift Detection
- **Cost Management:** Infracost, FinOps, Cost Estimation
- **Notifications:** Slack Integration
- **Deployment Controls:** Manual Approval, Infrastructure Deployment and Destruction
