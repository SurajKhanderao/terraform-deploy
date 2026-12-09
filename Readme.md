# Terraform AWS Infrastructure CI/CD Pipeline
## Complete Project Documentation – Beginner-Friendly Guide

**Project:** AWS Infrastructure Automation using Terraform and GitHub Actions  
**CI/CD Platform:** GitHub Actions  
**Cloud Provider:** AWS  
**Infrastructure as Code:** Terraform  
**Cost Estimation:** Infracost  
**Security Scanning:** Checkov and TFLint  
**Notifications:** Slack  
**Authentication:** GitHub OIDC  
**AWS Region:** `eu-west-1`

---

# 1. Project Overview

## 1.1 What are we building?

We are building an automated Terraform CI/CD pipeline using GitHub Actions.

The main purpose is to automate the process of validating, scanning, estimating costs, deploying and destroying AWS infrastructure.

Instead of manually running Terraform commands from our local machine, we use GitHub Actions to execute Terraform operations.

We have integrated the following components:

| Integration | Purpose |
|---|---|
| GitHub Actions | Automates the complete Terraform workflow |
| Terraform | Creates and manages AWS infrastructure |
| TFLint | Identifies Terraform coding mistakes and best-practice issues |
| Checkov | Scans Terraform code for security and compliance issues |
| Infracost | Estimates AWS infrastructure costs |
| AWS OIDC | Provides temporary AWS credentials without static access keys |
| Manual Approval | Prevents deployment or destruction without approval |
| S3 Backend | Stores Terraform state remotely |
| S3 Native Locking | Prevents concurrent Terraform state modifications |
| Slack | Sends pipeline results and infrastructure change reports |

## 1.2 Why do we need this pipeline?

Imagine we are working in a company where multiple developers modify Terraform code.

Without a CI/CD pipeline:

- Developers may introduce invalid Terraform configurations.
- Security issues may reach production.
- Infrastructure costs may increase unexpectedly.
- Someone may accidentally destroy important infrastructure.
- Team members may not know whether a deployment succeeded or failed.
- Multiple engineers may try to modify the same Terraform state simultaneously.

Our pipeline helps address these problems through automation.

## 1.3 Complete pipeline architecture

The overall workflow looks like this:

Developer pushes Terraform code → GitHub repository → Terraform CI checks → Infracost cost estimation → Pull request review → Terraform deployment → Manual approval → AWS infrastructure creation → Slack notification.

A separate workflow handles infrastructure destruction.

---

# 2. GitHub Repository Structure

A typical repository structure for this project:

```text
terraform-deploy/
│
├── .github/
│   └── workflows/
│       ├── terraform-ci.yml
│       ├── infracost.yml
│       ├── terraform-deploy.yml
│       └── terraform-destroy.yml
│
├── main.tf
├── variables.tf
├── outputs.tf
├── provider.tf
├── backend.tf
├── terraform.tfvars
│
└── README.md
```

### Explanation

- `main.tf`: Contains AWS infrastructure resources.
- `variables.tf`: Defines Terraform input variables.
- `outputs.tf`: Defines values Terraform should display after deployment.
- `provider.tf`: Defines the AWS provider and region.
- `backend.tf`: Configures remote Terraform state storage.
- `.github/workflows/`: Contains our GitHub Actions workflows.

Your actual Terraform files can be organized differently, depending on your project.

---

# 3. GitHub Repository Secrets

Before configuring the workflows, we need to understand GitHub Secrets.

## Why do we need secrets?

Some integrations require authentication credentials.

For example:

- Infracost requires an authentication token.
- Slack requires a webhook URL.
- Terraform may require an SSH private key if the configuration uses SSH provisioners.

We should never hardcode these values in Terraform files or GitHub Actions YAML.

## How to configure secrets

1. Open your GitHub repository.
2. Go to Settings.
3. Open Secrets and variables.
4. Select Actions.
5. Click New repository secret.
6. Enter the secret name and value.

### Secrets used in this project

| Secret | Purpose |
|---|---|
| `INFRACOST_CLI_AUTHENTICATION_TOKEN` | Authenticates Infracost CLI v2 |
| `SLACK_WEBHOOK_URL` | Allows GitHub Actions to send messages to Slack |
| `GITHUB_TOKEN` | GitHub automatically provides this token to workflows |

**Important:** `GITHUB_TOKEN` is automatically provided by GitHub Actions. We generally do not need to create it manually.

If your Terraform configuration requires a private SSH key, configure it separately as `SSH_PRIVATE_KEY` and pass it through a sensitive Terraform variable.

---

# 4. Terraform Remote Backend – S3

## 4.1 What is Terraform State?

Terraform maintains a state file named:

`terraform.tfstate`

It stores information about infrastructure managed by Terraform.

For example:

- VPC IDs
- Subnet IDs
- EC2 instance IDs
- Security group IDs
- Load balancer IDs

Terraform uses this information to understand which resources it manages and what changes are required.

## 4.2 Why use a remote backend?

By default, Terraform stores its state locally.

This creates problems when multiple engineers work on the same infrastructure.

For example:

- Engineer A has an outdated local state file.
- Engineer B has already modified the infrastructure.
- Engineer A runs Terraform Apply using outdated information.

This can create state conflicts and infrastructure management problems.

To solve this, we store Terraform state centrally in an S3 bucket.

## 4.3 Backend configuration

Our backend configuration:

```hcl
terraform {
  required_version = ">= 1.14.0"

  backend "s3" {
    bucket       = "terraform-state-3-tier-sgk"
    key          = "dev/terraform.tfstate"
    region       = "eu-west-1"
    encrypt      = true
    use_lockfile = true
  }
}
```

### Explanation

| Attribute | Purpose |
|---|---|
| `bucket` | S3 bucket where Terraform state is stored |
| `key` | Location of the state file inside the bucket |
| `region` | AWS region of the S3 bucket |
| `encrypt` | Enables server-side encryption |
| `use_lockfile` | Enables native S3 state locking |

## 4.4 What is state locking?

Suppose two engineers run Terraform Apply simultaneously.

Both may attempt to modify the same infrastructure and state file.

State locking prevents concurrent operations from modifying the state at the same time.

With native S3 locking, Terraform temporarily creates a lock object:

`dev/terraform.tfstate.tflock`

Terraform removes this lock after the operation finishes.

The lock file is not expected to remain permanently in S3.

## 4.5 Required IAM permissions

The GitHub Actions IAM role needs:

**For the S3 bucket:**
- `s3:ListBucket`

**For the state file:**
- `s3:GetObject`
- `s3:PutObject`

**For the lock file:**
- `s3:GetObject`
- `s3:PutObject`
- `s3:DeleteObject`

Enable S3 bucket versioning as an additional protection against accidental state-file deletion or modification.

## 4.6 Common errors

**Error: AccessDenied**

Possible reason:
- GitHub Actions IAM role does not have sufficient S3 permissions.

Solution:
- Check the S3 bucket ARN.
- Check state-file object permissions.
- Check lock-file permissions.
- Check the bucket policy.

**Error: Error acquiring the state lock**

Possible reason:
- Another Terraform operation is running.
- An old lock was left behind after an interrupted operation.

Solution:
- Check whether another Terraform operation is active.
- Inspect the lock information.
- Use `terraform force-unlock` only after confirming that no active operation owns the lock.

---

# 5. Workflow 1 – Terraform CI

File:

`.github/workflows/terraform-ci.yml`

## 5.1 What is CI?

CI stands for Continuous Integration.

Whenever developers push Terraform code to a feature branch or create a pull request against main, GitHub Actions automatically checks the code.

The purpose is to identify problems before the code reaches the deployment stage.

## 5.2 What have we integrated?

We have integrated:

1. Checkout Repository
2. Setup Terraform
3. Terraform Format
4. Terraform Init
5. Terraform Validate
6. TFLint
7. Checkov
8. Slack Notification

## 5.3 Step-by-step explanation

### Step 1: Checkout Repository

```yaml
- name: Checkout Code
  uses: actions/checkout@v4
```

Downloads the repository code into the GitHub Actions runner.

### Step 2: Setup Terraform

```yaml
- name: Setup Terraform
  uses: hashicorp/setup-terraform@v3
```

Installs Terraform on the GitHub Actions runner.

### Step 3: Terraform Format

```yaml
- name: Terraform Format
  run: terraform fmt -check -recursive
```

Checks whether Terraform files follow the standard formatting rules.

If formatting is incorrect, the workflow fails.

To fix locally:

```bash
terraform fmt -recursive
```

### Step 4: Terraform Init

```yaml
- name: Terraform Init
  run: terraform init -backend=false
```

Initializes Terraform and downloads the required providers.

Why `-backend=false`?

Our CI validation job does not need to access the S3 remote backend.

This avoids requiring AWS authentication just to validate the Terraform code.

### Step 5: Terraform Validate

```yaml
- name: Terraform Validate
  run: terraform validate
```

Checks whether Terraform configuration is syntactically and structurally valid.

It catches issues such as:
- Invalid resource arguments.
- Incorrect references.
- Missing required configuration.
- Invalid Terraform expressions.

### Step 6: TFLint

Setup:

```yaml
- name: Setup TFLint
  uses: terraform-linters/setup-tflint@v4
```

Initialize:

```yaml
- name: Initialize TFLint
  run: tflint --init
```

Run:

```yaml
- name: Run TFLint
  run: tflint --recursive
```

TFLint identifies Terraform-specific coding issues and best-practice violations.

Example:

- Missing required provider version.
- Incorrect Terraform configuration.
- Provider-specific warnings.
- Deprecated configuration patterns.

### Step 7: Checkov

Install:

```yaml
- name: Install Checkov
  run: pip install checkov
```

Run:

```yaml
- name: Run Checkov
  run: checkov -d . --framework terraform --soft-fail
```

Checkov scans Terraform configuration for security and compliance problems.

Examples:

- Security groups allowing unrestricted access.
- Missing VPC Flow Logs.
- Insecure resource configurations.
- Missing encryption.
- Publicly exposed resources.

**Important:** `--soft-fail` allows the workflow to continue even when Checkov finds policy violations. It reports findings but does not enforce them as blocking failures.

Remove `--soft-fail` when you want to enforce the checks.

### Step 8: Slack Notification

We integrated Slack notification at the end of the CI job.

It sends:

- Workflow name.
- Success or failure status.
- Repository.
- Branch.
- GitHub Actions run link.

We use:

```yaml
if: always()
continue-on-error: true
```

`if: always()` ensures the notification is attempted even if an earlier step fails.

`continue-on-error: true` prevents Slack delivery failure from changing the CI job result.

## 5.4 Common CI errors

| Error | Possible reason | Solution |
|---|---|---|
| Terraform format failed | Incorrect formatting | Run `terraform fmt -recursive` |
| Terraform Init failed | Provider download or configuration problem | Check provider configuration and network |
| Terraform Validate failed | Invalid Terraform configuration | Fix the reported HCL error |
| TFLint required_version warning | Missing Terraform version constraint | Add `required_version` |
| Missing provider version | Provider not defined in `required_providers` | Add provider source and version |
| Checkov failed | Security policy violation | Review the finding and fix or intentionally suppress it |
| Slack failed | Missing or incorrect webhook secret | Verify `SLACK_WEBHOOK_URL` |

---

# 6. Workflow 2 – Infracost Cost Estimation

File:

`.github/workflows/infracost.yml`

## 6.1 What is Infracost?

Infracost estimates the cost of cloud infrastructure defined in Terraform.

For example, suppose a developer adds:

- One EC2 instance.
- One NAT Gateway.
- One Application Load Balancer.
- One RDS database.

Infracost estimates the expected cost of these resources.

## 6.2 Why do we need it?

Imagine a developer modifies Terraform and introduces expensive resources.

Without cost estimation, the team may discover the increased AWS bill only after deployment.

Infracost helps us review expected cost changes before infrastructure is deployed.

## 6.3 When does it execute?

Our workflow runs when a pull request targets the `main` branch.

The workflow compares:

- Base branch Terraform code.
- Pull request Terraform code.

It calculates the cost difference and generates a report.

## 6.4 Authentication setup

We use the Infracost CLI v2 authentication token.

To configure it:

1. Open Infracost Cloud.
2. Open Organization Settings.
3. Go to CLI tokens.
4. Create a CLI v2 token.
5. Copy the token.
6. Open GitHub repository Settings.
7. Open Secrets and variables → Actions.
8. Create a secret named:

`INFRACOST_CLI_AUTHENTICATION_TOKEN`

Do not confuse CLI tokens with the older `INFRACOST_API_KEY`.

## 6.5 How does the workflow work?

### Step 1: Pull request trigger

```yaml
on:
  pull_request:
    branches:
      - main
```

The workflow runs when a pull request targets main.

### Step 2: Infracost container

```yaml
container: ghcr.io/infracost/ci:2
```

Runs the Infracost CI environment inside the GitHub Actions container.

### Step 3: Authentication

```yaml
env:
  INFRACOST_CLI_AUTHENTICATION_TOKEN: ${{ secrets.INFRACOST_CLI_AUTHENTICATION_TOKEN }}
  GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
```

The CLI token authenticates Infracost.

The GitHub token allows the workflow to interact with the pull request.

### Step 4: Checkout base branch

```yaml
- name: Checkout Base Branch
  uses: actions/checkout@v4
  with:
    ref: ${{ github.event.pull_request.base.sha }}
    path: base
```

Downloads the base branch code into a directory called `base`.

### Step 5: Checkout PR branch

```yaml
- name: Checkout PR Branch
  uses: actions/checkout@v4
  with:
    ref: ${{ github.event.pull_request.head.sha }}
    path: head
```

Downloads the pull request code into a directory called `head`.

Why do we need both?

We need two versions of the Terraform code to calculate the cost difference.

### Step 6: Generate cost difference

```bash
infracost-ci diff \
  --base-path base \
  --head-path head \
  --comment-out-file infracost-comment.md
```

This compares the base and pull request configurations.

The `--comment-out-file` option writes the generated report into a Markdown file instead of posting it automatically.

### Step 7: Upload cost report

We upload the generated report as a GitHub Actions artifact.

This makes it available to another job.

### Step 8: Send report to Slack

Our second job downloads the artifact.

It then:
- Reads the Markdown report.
- Posts the report to the pull request.
- Sends the report to Slack using the incoming webhook.

This is why we use two separate jobs.

## 6.6 Common Infracost errors

### Error 1: INFRACOST_CLI_AUTHENTICATION_TOKEN is missing

Reason:
- GitHub secret is missing.
- Secret name is incorrect.
- Token is invalid.

Solution:
- Create a CLI v2 token.
- Save it as `INFRACOST_CLI_AUTHENTICATION_TOKEN`.
- Check the environment variable name.

### Error 2: INFRACOST_API_KEY is not set

Reason:
- An older Infracost setup step is still being used.

Solution:
- Remove the legacy `infracost/actions/setup@v3` step that expects `INFRACOST_API_KEY`.
- Use CLI v2 authentication.

### Error 3: Cost report artifact not found

Reason:
- First job failed before uploading the artifact.
- Artifact name does not match.
- Download step uses the wrong artifact path.

Solution:
- Check whether the first job completed successfully.
- Ensure both artifact names match.

### Error 4: Pull request comment permission denied

Reason:
- GitHub token does not have sufficient permissions.

Solution:
- Add `pull-requests: write` permission to the appropriate job or workflow.

### Error 5: Slack message is too large

Reason:
- The full cost report exceeds Slack message limits.

Solution:
- Split the report into smaller messages or send a report link/artifact instead of sending the entire report as one message.

---

# 7. Workflow 3 – AWS Authentication Using GitHub OIDC

## 7.1 What is OIDC?

OIDC stands for OpenID Connect.

It allows GitHub Actions to authenticate with AWS without storing permanent AWS access keys in GitHub Secrets.

## 7.2 Why do we need OIDC?

The traditional approach uses:

- AWS_ACCESS_KEY_ID
- AWS_SECRET_ACCESS_KEY

These are long-lived credentials.

If leaked, someone could use them until they are disabled or rotated.

With OIDC, GitHub provides an identity token, and AWS exchanges it for temporary credentials after validating the token.

## 7.3 How does OIDC work?

1. GitHub Actions starts a workflow.
2. GitHub generates an OIDC identity token.
3. The AWS credentials action requests the token.
4. AWS validates the token against the configured GitHub OIDC provider.
5. AWS checks the IAM role trust policy.
6. AWS provides temporary credentials.
7. GitHub Actions uses those credentials to access AWS.

## 7.4 AWS configuration

### Step 1: Create GitHub OIDC provider

In AWS IAM:

- Open Identity providers.
- Add an OpenID Connect provider.
- Provider URL:

`https://token.actions.githubusercontent.com`

- Audience:

`sts.amazonaws.com`

### Step 2: Create IAM role

Create a role for GitHub Actions.

The role should trust the GitHub OIDC provider.

Its trust policy must restrict which repository and branch can assume the role.

Example subject condition for a conventional repository identity:

```json
{
  "StringEquals": {
    "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
    "token.actions.githubusercontent.com:sub": "repo:OWNER/REPOSITORY:ref:refs/heads/main"
  }
}
```

Use the actual subject claim from your GitHub token. In our earlier troubleshooting, the subject format differed from the conventional repository format, so do not copy this example blindly.

### Step 3: Attach IAM permissions

The role needs permissions for the infrastructure Terraform manages.

It also needs the required S3 backend permissions.

Avoid giving unnecessary administrator permissions.

### Step 4: Configure GitHub Actions permissions

```yaml
permissions:
  id-token: write
  contents: read
```

`id-token: write` allows the workflow to request an OIDC token.

It does not give the workflow permission to modify AWS resources by itself.

AWS permissions are controlled by the IAM role.

### Step 5: Configure AWS credentials

Our deployment workflow uses:

```yaml
- name: Configure AWS Credentials
  uses: aws-actions/configure-aws-credentials@v6
  with:
    role-to-assume: arn:aws:iam::749794722126:role/github-action
    aws-region: eu-west-1
```

### Step 6: Verify AWS identity

```yaml
- name: Verify AWS Identity
  run: aws sts get-caller-identity
```

This confirms which AWS account and IAM role the GitHub Actions runner is using.

## 7.5 Common OIDC errors

| Error | Possible reason | Solution |
|---|---|---|
| Not authorized to perform AssumeRoleWithWebIdentity | Trust policy mismatch | Check `sub` and `aud` claims |
| InvalidClientTokenId | Invalid or missing AWS credentials | Check OIDC configuration and credential environment variables |
| AccessDenied | IAM role lacks required permissions | Update the role policy |
| GitHub OIDC permission error | Missing workflow permission | Add `id-token: write` |
| S3 AccessDenied | Missing backend permissions | Check bucket and object permissions |

**Important:** OIDC authentication and AWS authorization are two different things.

OIDC establishes identity. IAM permissions decide what that identity can do.

---

# 8. Workflow 4 – Terraform Deployment

File:

`.github/workflows/terraform-deploy.yml`

## 8.1 What is this workflow?

This workflow deploys the Terraform infrastructure into AWS.

It runs when:

- Code is pushed to main.
- A user manually triggers the workflow using `workflow_dispatch`.

## 8.2 Why do we need manual approval?

We do not want every Terraform change to reach AWS automatically.

Before deployment, someone should review the Terraform plan.

For example, a plan may show:

- Two EC2 instances will be created.
- One security group will be modified.
- One database will be replaced.

We should review these changes before applying them.

## 8.3 Workflow execution

### Step 1: Checkout Repository

```yaml
- name: Checkout Repository
  uses: actions/checkout@v4
```

Downloads Terraform configuration.

### Step 2: Setup Terraform

```yaml
- name: Setup Terraform
  uses: hashicorp/setup-terraform@v3
  with:
    terraform_version: 1.14.3
```

Installs the selected Terraform version.

### Step 3: Configure AWS Credentials

Uses GitHub OIDC to assume the AWS IAM role.

### Step 4: Verify AWS Identity

```bash
aws sts get-caller-identity
```

Confirms AWS authentication.

### Step 5: Terraform Init

```bash
terraform init
```

Initializes Terraform and connects to the configured remote backend.

### Step 6: Terraform Validate

```bash
terraform validate
```

Checks Terraform configuration validity.

### Step 7: Terraform Plan

```bash
terraform plan -input=false -out=tfplan
```

Generates a Terraform execution plan and saves it as `tfplan`.

Why use `-out=tfplan`?

It saves the exact plan that we want to review and later apply.

### Step 8: Manual Approval

We use:

```yaml
- name: Manual Approval
  uses: trstringer/manual-approval@v1
  with:
    secret: ${{ secrets.GITHUB_TOKEN }}
    approvers: SurajKhanderao
    minimum-approvals: 1
    issue-title: "Approve Terraform Production Deployment"
    issue-body: "Please review and approve the Terraform deployment."
```

This action creates a GitHub issue for approval.

The configured approver reviews the request and approves it.

The workflow waits until the approval requirement is met.

### Step 9: Terraform Apply

```bash
terraform apply -input=false -auto-approve tfplan
```

This applies the previously generated and approved plan.

Important:

`-auto-approve` skips Terraform's interactive confirmation.

It does not bypass the GitHub manual approval step.

### Step 10: Generate resource summary

After deployment, we use:

```bash
terraform show -json tfplan > tfplan.json
```

This converts the saved Terraform plan into JSON.

We use `jq` to extract resource changes.

The summary identifies:

- CREATE
- UPDATE
- DELETE
- REPLACE

### Step 11: Send deployment report to Slack

The Slack notification includes:

- Deployment status.
- AWS region.
- Repository.
- Branch.
- Resources changed.
- GitHub Actions workflow link.

## 8.4 Example Slack message

```text
Terraform Deployment Report

Status: SUCCESS
AWS Region: eu-west-1

Repository: terraform-deploy
Branch: main

Resource Changes:

CREATE
- aws_vpc.my_vpc
- aws_subnet.public_subnet

UPDATE
- aws_security_group.app_sg

View Workflow Run
```

The resource names above are examples. The actual report comes from your Terraform plan.

## 8.5 Common deployment errors

| Error | Reason | Solution |
|---|---|---|
| Terraform Init failed | Backend or provider problem | Check backend configuration and AWS access |
| OIDC authentication failed | IAM trust policy issue | Verify OIDC provider and role trust |
| Terraform Plan failed | Invalid Terraform or AWS permission | Inspect the Terraform error |
| Manual approval does not work | Missing GitHub issue permission | Add `issues: write` |
| Resource already exists | Resource exists outside Terraform state | Inspect the resource and state before importing or changing configuration |
| Apply failed | AWS API error or configuration problem | Review the failed resource and AWS error |
| SSH private key not found | Local Windows key path is unavailable on runner | Use a GitHub Secret and `TF_VAR_` variable |
| Lock acquisition failed | Another Terraform operation is running | Check active operations before unlocking |

## 8.6 Important plan-file consideration

The saved `tfplan` is the plan that was reviewed and approved.

Terraform applies that saved plan rather than generating a new plan automatically.

If the state or infrastructure changes in the meantime, the saved plan can become stale and Terraform may reject it.

Also, plan files can contain sensitive information. Do not publish them as public artifacts or commit them to Git.

---

# 9. Workflow 5 – Terraform Destroy

File:

`.github/workflows/terraform-destroy.yml`

## 9.1 What is this workflow?

This workflow destroys AWS infrastructure managed by Terraform.

It is triggered manually using:

```yaml
on:
  workflow_dispatch:
```

We intentionally do not trigger infrastructure destruction automatically on every Git push.

## 9.2 Why do we need a separate destroy workflow?

Destroying infrastructure is a high-impact operation.

For example, it may remove:

- EC2 instances.
- VPCs.
- Subnets.
- Security groups.
- Load balancers.
- Databases.

A separate workflow provides better control and reduces accidental deletion risks.

## 9.3 Workflow execution

### Step 1: Checkout Repository

Downloads Terraform code.

### Step 2: Setup Terraform

Installs Terraform 1.14.3.

### Step 3: Configure AWS Credentials

Authenticates using GitHub OIDC.

### Step 4: Verify AWS Identity

Confirms the AWS account and role.

### Step 5: Terraform Init

Connects to the S3 backend.

### Step 6: Terraform Validate

Checks configuration validity.

### Step 7: Terraform Destroy Plan

```bash
terraform plan -destroy -input=false -out=destroy.tfplan
```

Creates a plan that identifies which resources Terraform intends to destroy.

It does not delete anything yet.

### Step 8: Manual Approval

The workflow waits for the configured GitHub approver.

The approver should review the destroy plan before approving.

### Step 9: Terraform Destroy Apply

```bash
terraform apply -input=false -auto-approve destroy.tfplan
```

Executes the previously approved destroy plan.

### Step 10: Generate Destroy Summary

We use:

```bash
terraform show -json destroy.tfplan > destroy-plan.json
```

Then `jq` extracts the planned resource changes.

### Step 11: Send Slack notification

The notification includes:

- Destroy workflow status.
- AWS region.
- Repository.
- Branch.
- Resources planned for deletion.
- Workflow run link.

## 9.4 Example Slack notification

```text
Terraform Destroy Report

Status: SUCCESS
AWS Region: eu-west-1

Resource Changes:

DELETE
- aws_instance.bastion
- aws_subnet.public_subnet
- aws_vpc.my_vpc

View Workflow Run
```

## 9.5 Common destroy errors

| Error | Reason | Solution |
|---|---|---|
| Destroy plan failed | Terraform configuration or state problem | Inspect Terraform error |
| Manual approval failed | GitHub permissions missing | Check `issues: write` |
| Apply failed | AWS dependency or permission problem | Inspect the failed resource |
| State lock error | Another operation is running | Check active operations |
| Resource deletion failed | AWS dependency or deletion protection | Check resource dependencies and protection settings |
| State file unavailable | Backend or IAM permission issue | Check S3 access |

**Critical safety point:**

Do not accidentally include your Terraform state bucket or backend resources in the infrastructure destroy scope.

The state backend must remain available while Terraform is managing and destroying the application infrastructure.

---

# 10. Slack Integration – Complete Notification Setup

## 10.1 Why do we need Slack?

Slack allows the team to receive pipeline notifications without continuously opening GitHub Actions.

It helps developers and DevOps engineers quickly understand what happened.

## 10.2 How to configure Slack Incoming Webhooks

1. Open Slack API.
2. Create a new app.
3. Select Create from scratch.
4. Choose your Slack workspace.
5. Open Incoming Webhooks.
6. Enable Incoming Webhooks.
7. Click Add New Webhook to Workspace.
8. Select the channel.
9. Authorize the application.
10. Copy the generated webhook URL.

Store this URL in GitHub Secrets as:

`SLACK_WEBHOOK_URL`

Never hardcode the webhook URL into YAML files.

## 10.3 What notifications have we integrated?

| Workflow | Slack message |
|---|---|
| Terraform CI | Success/failure status |
| Infracost | Actual Terraform cost report |
| Terraform Deploy | Deployment status and resource changes |
| Terraform Destroy | Destroy status and resource changes |

## 10.4 How does Slack notification work?

GitHub Actions executes a shell command that creates a JSON payload.

The payload contains the information we want to send.

Then `curl` sends the payload to the Slack Incoming Webhook URL.

Example:

```bash
curl --fail --silent --show-error \
  -X POST \
  -H "Content-Type: application/json" \
  --data @slack_payload.json \
  "$SLACK_WEBHOOK_URL"
```

## 10.5 Common Slack errors

| Error | Reason | Solution |
|---|---|---|
| Secret not found | Incorrect secret name | Verify `SLACK_WEBHOOK_URL` |
| Invalid webhook URL | Incorrect or revoked URL | Generate a new webhook |
| curl command failed | Network or webhook issue | Inspect curl output |
| Slack message missing | Notification step did not execute | Check `if: always()` |
| Message too large | Payload exceeds Slack limits | Split the report or share an artifact link |

---

# 11. Complete Pipeline Execution Flow

This is how all our integrations work together.

## Stage 1 – Developer creates feature branch

Developer modifies Terraform code and pushes it to GitHub.

## Stage 2 – Terraform CI

GitHub Actions runs:

1. Terraform Format.
2. Terraform Init.
3. Terraform Validate.
4. TFLint.
5. Checkov.
6. Slack notification.

## Stage 3 – Pull request

Developer creates a pull request against main.

## Stage 4 – Infracost

Infracost compares the base and pull request configurations.

It generates the cost report and sends it to Slack.

The report is also posted to the pull request by our reporting job.

## Stage 5 – Code review and merge

The team reviews the code and cost changes.

Once approved, the pull request is merged into main.

## Stage 6 – Terraform deployment

The deployment workflow:

1. Authenticates with AWS using OIDC.
2. Initializes Terraform.
3. Validates Terraform.
4. Generates Terraform plan.
5. Waits for manual approval.
6. Applies the approved plan.
7. Generates resource summary.
8. Sends Slack notification.

## Stage 7 – Terraform destroy

When infrastructure needs to be removed:

1. A user manually triggers the destroy workflow.
2. Terraform generates a destroy plan.
3. The approver reviews and approves.
4. Terraform applies the destroy plan.
5. A resource summary is generated.
6. Slack receives the destroy report.

---

# 12. Common Problems We Encountered During Integration

This section is especially useful when recreating the project or troubleshooting it later.

| Problem | Why it happened | How we addressed it |
|---|---|---|
| TFLint required_version warning | Terraform version constraint was missing | Added `required_version` |
| Missing provider version | Null provider did not have a version constraint | Added it to `required_providers` |
| Checkov security findings | Terraform resources violated security policies | Reviewed findings and used appropriate fixes or intentional skips |
| Infracost authentication error | Wrong or missing authentication variable | Switched to CLI v2 token |
| INFRACOST_API_KEY missing | Legacy setup action expected an older API key | Replaced legacy authentication |
| Slack webhook setup confusion | Webhook was not yet configured | Created an Incoming Webhook |
| Manual approval permission error | Workflow lacked GitHub issue permissions | Added `issues: write` |
| AWS OIDC authentication failure | Trust policy subject did not match the actual GitHub OIDC subject | Inspected OIDC claims and corrected the trust policy |
| Terraform plan path issue | Runner could not access a local Windows key path | Used GitHub Secrets and Terraform variables |
| Terraform formatting failure | HCL formatting did not match Terraform formatter | Ran `terraform fmt -recursive` |
| S3 state locking issue | Missing lock-file permissions or active lock | Checked IAM permissions and active operations |
| Slack cost report job failed | Authentication or artifact handoff issue | Checked the Infracost job, artifact upload and download |

---

# 13. Important Commands to Remember

These commands are useful when testing locally.

### Terraform commands

```bash
terraform fmt -recursive
```

Formats Terraform files.

```bash
terraform init
```

Initializes Terraform.

```bash
terraform init -backend=false
```

Initializes providers without connecting to the configured backend.

```bash
terraform validate
```

Validates Terraform configuration.

```bash
terraform plan
```

Previews infrastructure changes.

```bash
terraform plan -out=tfplan
```

Saves a Terraform execution plan.

```bash
terraform apply tfplan
```

Applies the saved plan.

```bash
terraform plan -destroy
```

Previews infrastructure destruction.

```bash
terraform show -json tfplan
```

Displays the saved plan as JSON.

```bash
tflint --init
tflint --recursive
```

Initializes and runs TFLint.

```bash
checkov -d . --framework terraform
```

Scans Terraform configuration using Checkov.

```bash
aws sts get-caller-identity
```

Checks the current AWS identity.

---

# 14. Recommended Improvements Before Using in Production

The pipeline is a good learning and portfolio project. Before using it for actual production infrastructure, consider the following improvements.

### 1. Use GitHub Environments

Create a protected GitHub Environment called `production`.

Configure required reviewers so production deployments require approval.

### 2. Restrict OIDC trust policy

Allow only the intended repository and branch or protected environment to assume the AWS role.

### 3. Restrict AWS IAM permissions

Avoid using unrestricted AdministratorAccess.

Grant only the permissions needed to manage the infrastructure.

### 4. Protect Terraform state

Enable S3 versioning, encryption and suitable bucket policies.

### 5. Protect destroy workflow

Keep destroy manually triggered and require approval.

Consider restricting who can run it.

### 6. Add workflow concurrency

Prevent multiple deployment or destroy workflows from modifying the same Terraform state simultaneously.

### 7. Secure Terraform plan files

Plan files may contain sensitive information.

Do not expose them publicly or commit them to Git.

### 8. Add production security gates

Review Checkov findings and decide which must block deployment.

Do not rely on `--soft-fail` for mandatory production security checks.

### 9. Handle Slack message size

Large infrastructure reports may exceed Slack message limits. Consider sending a short summary with a link to the full report.

### 10. Protect backend infrastructure

Keep the S3 backend outside the application infrastructure destroy scope.

---

# 15. Final Project Checklist

Use this checklist whenever you recreate the pipeline.

## GitHub configuration

- [ ] Repository created.
- [ ] Terraform files pushed.
- [ ] Four workflow files created.
- [ ] Required GitHub Secrets configured.
- [ ] Slack Incoming Webhook configured.

## AWS configuration

- [ ] GitHub OIDC provider created.
- [ ] IAM role created.
- [ ] Trust relationship configured.
- [ ] Required AWS permissions attached.
- [ ] S3 backend bucket created.
- [ ] S3 versioning enabled.
- [ ] Native S3 locking permissions configured.

## Terraform CI

- [ ] Terraform Format working.
- [ ] Terraform Init working.
- [ ] Terraform Validate working.
- [ ] TFLint working.
- [ ] Checkov working.
- [ ] Slack notification working.

## Infracost

- [ ] CLI v2 token created.
- [ ] GitHub secret configured.
- [ ] Base branch checkout working.
- [ ] PR branch checkout working.
- [ ] Cost comparison working.
- [ ] Report artifact uploaded and downloaded.
- [ ] GitHub PR report working.
- [ ] Slack cost report working.

## Terraform Deploy

- [ ] AWS OIDC authentication working.
- [ ] Terraform Init working.
- [ ] Terraform Plan working.
- [ ] Manual approval working.
- [ ] Terraform Apply working.
- [ ] Resource summary working.
- [ ] Slack deployment notification working.

## Terraform Destroy

- [ ] Manual workflow trigger working.
- [ ] Destroy plan generated.
- [ ] Manual approval working.
- [ ] Terraform Destroy Apply working.
- [ ] Resource summary generated.
- [ ] Slack destroy notification working.

---

# 16. Interview Explanation – How to Explain This Project

If an interviewer asks:

**"Explain your Terraform CI/CD pipeline."**

You can explain it like this:

"I implemented an automated Terraform CI/CD pipeline using GitHub Actions to manage AWS infrastructure.

Whenever developers push Terraform code to feature branches or create pull requests, our CI workflow performs Terraform formatting, validation, TFLint checks and Checkov security scanning.

We also integrated Infracost to estimate infrastructure cost differences between the base branch and pull request branch. The cost report is shared through GitHub and Slack so the team can review cost changes before deployment.

For AWS authentication, I configured GitHub OIDC with an IAM role. This allows GitHub Actions to assume the role and obtain temporary AWS credentials instead of storing permanent AWS access keys.

After code review and merging into main, our deployment workflow initializes Terraform, generates a saved execution plan and waits for manual approval. Once approved, it applies the saved plan to AWS.

We also created a separate manually triggered destroy workflow with approval to safely remove infrastructure.

Finally, I integrated Slack notifications for CI status, Infracost reports, deployment resource changes and destroy reports.

Terraform state is stored remotely in S3 with native state locking to prevent concurrent modifications."

---

# 17. Official Documentation

Use these resources when you need to revisit the configuration.

- Terraform: https://developer.hashicorp.com/terraform/docs
- Terraform S3 Backend: https://developer.hashicorp.com/terraform/language/backend/s3
- GitHub Actions: https://docs.github.com/en/actions
- GitHub OIDC: https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-cloud-providers
- AWS Credentials Action: https://github.com/aws-actions/configure-aws-credentials
- TFLint: https://github.com/terraform-linters/tflint
- Checkov: https://www.checkov.io/
- Infracost GitHub Actions: https://www.infracost.io/docs/integrations/github_actions/
- Slack Incoming Webhooks: https://api.slack.com/messaging/webhooks

---

# Final Takeaway

The main purpose of this project is to automate the complete Terraform infrastructure lifecycle:

**Validate → Scan → Estimate Cost → Review → Approve → Deploy → Monitor → Destroy**

This project demonstrates practical knowledge of Terraform, AWS, GitHub Actions, DevSecOps, FinOps, OIDC authentication, infrastructure approval processes and CI/CD automation.

Use this document as your reference whenever you need to rebuild, troubleshoot, explain or extend the pipeline.
