# Terraform on Azure: Infrastructure as Code Training

Demo repository for a 90-minute training on **Infrastructure as Code with Terraform**. It shows, end to end, how one change travels from a laptop through Git and a CI/CD pipeline into Azure:

1. Write Terraform code and run it locally.
2. Open a pull request. The pipeline formats, validates, lints and **plans**, then posts the plan as a comment.
3. Review and merge.
4. The pipeline plans again on `main` and waits for an **approval**.
5. It **applies exactly the reviewed plan** and the website changes.

What gets deployed is deliberately small: a resource group and a storage account that serves a static web page. It costs a few cents a day, is created in about a minute, and the result is visible in a browser.

## Architecture at a glance

```mermaid
flowchart LR
    dev["Developer<br/>laptop"] -- "git push / PR" --> gh["GitHub<br/>repository"]
    gh -- "workflow" --> runner["GitHub-hosted runner<br/>ubuntu-latest"]
    runner -- "OIDC token" --> entra["Microsoft Entra ID<br/>federated credential"]
    entra -- "access token" --> runner
    runner -- "terraform plan / apply" --> azure["Azure subscription<br/>rg-iacdemo-demo"]
    runner <-- "state + lock" --> state[("Azure Storage<br/>tfstate")]
    dev -. "az login + terraform" .-> azure
```

- **No secrets anywhere.** GitHub Actions logs in to Azure with OpenID Connect. Azure trusts GitHub's short-lived token through a federated credential on a managed identity. The repository only holds IDs as variables.
- **Remote state** lives in an Azure Storage account with blob versioning, soft delete and locking.
- **What is applied is what was reviewed.** The plan file from the plan job is handed to the apply job as an artifact.

Details: [docs/architecture.md](docs/architecture.md)

## Repository layout

```
.
├── .github/
│   ├── workflows/
│   │   ├── terraform.yml        # plan on PR, plan + approval + apply on main
│   │   └── drift.yml            # scheduled drift detection
│   ├── dependabot.yml           # keeps actions and providers up to date
│   └── pull_request_template.md
├── bootstrap/
│   ├── bootstrap.sh             # one-time Azure + GitHub setup
│   └── teardown.sh              # removes everything again
├── infra/                       # the Terraform root module
│   ├── versions.tf              # Terraform and provider versions
│   ├── providers.tf             # azurerm provider, no credentials in code
│   ├── backend.tf               # remote state (values in backend.hcl)
│   ├── backend.hcl.example
│   ├── variables.tf
│   ├── main.tf                  # resource group + module call per website
│   ├── moved.tf                 # refactoring history (part 2 of the training)
│   ├── outputs.tf
│   ├── terraform.tfvars         # the values you change in the demo
│   ├── modules/static-website/  # reusable module: storage account + page
│   └── .tflint.hcl
└── docs/
    ├── setup.md                 # step-by-step setup
    ├── architecture.md          # components, authentication, security choices
    ├── pipeline.md              # how the workflows work
    ├── demo-script.md           # the trainer's script for the live demo
    ├── terraform-basics.md      # cheat sheet for participants
    └── troubleshooting.md
```

## Quick start

**Prerequisites:** Azure CLI, GitHub CLI, Terraform ≥ 1.9, `openssl`, an Azure subscription where you are **Owner** (or Contributor plus User Access Administrator).

```bash
# 1. Log in
az login
gh auth login

# 2. Create the GitHub repository (once) and push this code
gh repo create anwendt/terraform-azure-iac-training --private --source . --push

# 3. Create Azure state backend, identity, GitHub variables and environment
./bootstrap/bootstrap.sh

# 4. First run from the laptop
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
cd infra
terraform init -backend-config=backend.hcl
terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=darwin_amd64
terraform plan
terraform apply

# 5. Commit the backend config and the lock file
cd ..
git add infra/backend.hcl infra/.terraform.lock.hcl
git commit -m "Configure backend and lock providers"
git push
```

Open the URL from the `website_urls` output in a browser. From now on, every change goes through a pull request.

The full walkthrough, including what each step creates, is in [docs/setup.md](docs/setup.md).

## Running the demo

The trainer's script with timings, commands and talking points is in [docs/demo-script.md](docs/demo-script.md). In short:

```bash
git switch -c change-message
# edit "message" in infra/terraform.tfvars
git commit -am "Change website message"
git push -u origin change-message
gh pr create --fill
```

Then show the checks and the plan comment, merge, approve the `production` environment and reload the website.

## The pipeline

| Event | Jobs | Result |
|---|---|---|
| Pull request to `main` | `plan` | fmt, validate, tflint, plan; plan posted as a PR comment |
| Push to `main` | `plan` → `apply` | apply waits for approval on `production`, then applies the saved plan |
| Schedule / manual | `drift` | fails if Azure differs from the code on `main` |

More: [docs/pipeline.md](docs/pipeline.md)

## Costs and cleanup

The demo resources (Standard LRS storage account with a few KB of data) cost a few cents per day. The state account costs about the same. Remove everything after the training:

```bash
./bootstrap/teardown.sh            # Azure resources
./bootstrap/teardown.sh --github   # plus GitHub variables and environment
```

## GitHub plan note

The approval step uses **required reviewers** on the `production` environment. GitHub offers them on every plan for **public** repositories, but for **private** repositories only with **GitHub Enterprise**; Pro and Team are not enough. Branch protection on private repositories needs GitHub Pro, Team or Enterprise.

| Repository | Free | Pro / Team | Enterprise |
|---|---|---|---|
| Public | approval gate and branch protection | approval gate and branch protection | approval gate and branch protection |
| Private | neither | branch protection only | approval gate and branch protection |

Without required reviewers the pipeline still works: the apply job runs right after the merge instead of waiting for approval. The bootstrap script detects this and prints a warning. For a training, a public repository is the simplest option; it only contains IDs, no secrets.

## Further reading

- [Terraform documentation](https://developer.hashicorp.com/terraform/docs)
- [AzureRM provider documentation](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs)
- [GitHub Actions: OpenID Connect in Azure](https://docs.github.com/en/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-azure)
- [OpenTofu](https://opentofu.org/), the open-source fork of Terraform
