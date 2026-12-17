# Setup

This guide takes you from an empty Azure subscription to a working pipeline. Plan about 20 minutes the first time.

## 1. Prerequisites

| Tool | Check | Notes |
|---|---|---|
| Azure CLI | `az version` | logged in with `az login` |
| GitHub CLI | `gh --version` | logged in with `gh auth login` (scopes `repo`, `workflow`) |
| Terraform | `terraform version` | 1.9 or newer |
| openssl | `openssl version` | used for a random name suffix |
| TFLint (optional) | `tflint --version` | the pipeline runs it anyway |

Azure permissions: **Owner** on the subscription, or **Contributor** plus **User Access Administrator**. The bootstrap creates role assignments, which plain Contributor cannot do.

GitHub: in **private** repositories, required reviewers on environments (the approval gate) need **GitHub Enterprise**, and branch protection needs GitHub Pro, Team or Enterprise. In **public** repositories both work on every plan. Without required reviewers the demo still works, only without the approval step. See the table in the [README](../README.md#github-plan-note).

## 2. Create the GitHub repository

If the repository does not exist on GitHub yet:

```bash
cd ~/Development/github/anwendt/terraform-azure-iac-training
git add .
git commit -m "Initial training demo"
gh repo create anwendt/terraform-azure-iac-training --private --source . --push \
  --description "Terraform on Azure: Infrastructure as Code training demo"
```

The first workflow run on `main` fails at `terraform init`, because `infra/backend.hcl` does not exist yet. That is expected; the bootstrap in the next step creates it.

The repository name matters: the federated credentials in Azure are bound to `repo:anwendt/terraform-azure-iac-training:...`. If you rename the repository, run the bootstrap again with the new `GITHUB_REPO`.

## 3. Run the bootstrap

```bash
./bootstrap/bootstrap.sh
```

It shows a summary and asks for confirmation. Then it creates:

**In Azure**

| Resource | Name | Purpose |
|---|---|---|
| Resource group | `rg-iacdemo-tfstate` | holds state and identity |
| Storage account | `stiacdemotf<random>` | Terraform state, versioning and soft delete on |
| Blob container | `tfstate` | state file `demo.tfstate` |
| Managed identity | `id-iacdemo-github` | the identity GitHub Actions logs in as |
| Federated credentials | `github-pull-request`, `github-main`, `github-env-production` | trust GitHub's OIDC tokens for exactly these runs |
| Role assignment | Contributor on the subscription | lets the pipeline create the demo resources |
| Role assignment | Storage Blob Data Contributor on the state account | for the identity and for you |

To limit the identity to one resource group instead of the whole subscription, run with `ROLE_SCOPE=resource-group`. The script then pre-creates `rg-iacdemo-demo` and prints the `terraform import` command you need once.

**In GitHub**

- Repository variables `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`
- Environment `production` with you as required reviewer
- Branch protection on `main`: pull request required, the `plan` check must pass

**Locally**

- `infra/backend.hcl` with the state backend settings

Settings can be overridden with environment variables, for example:

```bash
PREFIX=iacdemo2 LOCATION=germanywestcentral ./bootstrap/bootstrap.sh
```

If you change `PREFIX`, change `prefix` in `infra/terraform.tfvars` to the same value.

## 4. First local run

```bash
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)   # required by azurerm 4.x
cd infra
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
terraform output website_urls
```

Open the URL. You should see the magenta demo page.

Then lock the provider versions for all platforms that will run Terraform (your Mac and the Linux runner):

```bash
terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=darwin_amd64
```

## 5. Commit backend config and lock file

```bash
cd ..
git add infra/backend.hcl infra/.terraform.lock.hcl
git commit -m "Configure backend and lock providers"
git push
```

This push to `main` triggers the pipeline. Because you already applied locally, the plan shows `No changes.` and the apply job is skipped.

## 6. Verify the pipeline

```bash
git switch -c verify-pipeline
sed -i '' 's/Hello from Terraform!/Pipeline works!/' infra/terraform.tfvars   # macOS sed
git commit -am "Verify pipeline"
git push -u origin verify-pipeline
gh pr create --fill
gh pr checks --watch
```

Check that the PR has a plan comment. Merge it, approve the `production` environment in the Actions tab, and reload the website. Then reset the message the same way, so the demo starts from a clean state.

## 7. Before the training

- Run through [demo-script.md](demo-script.md) once.
- Make sure the site shows the default message and `main` is clean.
- Run the `drift-detection` workflow manually: it should be green.
- Take screenshots of each step as a fallback.
