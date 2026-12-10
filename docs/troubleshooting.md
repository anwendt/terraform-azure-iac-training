# Troubleshooting

## Authentication

**`AADSTS70021` / `AADSTS700213: No matching federated identity record found for presented assertion`**
The subject of GitHub's token does not match any federated credential. The error message contains the subject GitHub sent. Typical causes:

- GitHub sends the **immutable** subject format (`repo:anwendt@26227340/terraform-azure-iac-training@1490553635:...`), but only the classic one (`repo:anwendt/terraform-azure-iac-training:...`) is registered. Earlier versions of the bootstrap only registered the classic format; re-run the current `bootstrap/bootstrap.sh`.
- The repository was renamed or transferred (classic format only).
- The workflow runs on a branch other than `main` without a pull request, or the environment is not called `production`.

Compare the subject in the error with the registered ones:

```bash
az identity federated-credential list --identity-name id-iacdemo-github \
  --resource-group rg-iacdemo-tfstate --query "[].subject" -o tsv
```

Fix: re-run `bootstrap/bootstrap.sh` with the right `GITHUB_REPO`.

**`subscription ID could not be determined and was not specified`** (azurerm 4.x)
Locally: `export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)`. In the pipeline: check the repository variable `AZURE_SUBSCRIPTION_ID`.

**`AuthorizationFailed` right after the bootstrap**
New role assignments can take a few minutes to become active. Wait and re-run the job.

## State backend

**`403 ... This request is not authorized to perform this operation using this permission`** during `terraform init`
The identity (or your user) lacks *Storage Blob Data Contributor* on the state account, or the assignment is still propagating. Re-run the bootstrap; it adds missing assignments.

**`Error acquiring the state lock`**
Another run holds the lock, or a run was cancelled during plan/apply. Check that no workflow is running, then:

```bash
terraform force-unlock <LOCK_ID>
```

## Plan and apply

**`Saved plan is stale`**
The state changed between plan and apply. Re-run the workflow on `main` to create a fresh plan.

**`Key based authentication is not permitted on this storage account`**
An Azure Policy in your subscription disables shared-key access on storage accounts. The blob upload of `index.html` uses the account key. Options: exclude the demo resource group from the policy, or set `storage_use_azuread = true` in `providers.tf` and give the pipeline identity *Storage Blob Data Contributor* on the website storage account (requires the identity to be allowed to create role assignments, or a manual assignment after the first apply).

**`StorageAccountAlreadyTaken`**
Storage account names are global. The random suffix makes collisions unlikely; if it happens, taint the suffix and apply again:

```bash
terraform apply -replace=random_string.suffix
```

**Format check fails in the pipeline**
Run `terraform fmt -recursive` in `infra/` and commit.

## GitHub

**The apply job does not wait for approval**
The environment `production` has no required reviewers. In private repositories they are only available with GitHub Enterprise; with Free, Pro or Team the "Deployment protection rules" section does not even appear under Settings → Environments → production. Options: make the repository public and re-run `bootstrap/bootstrap.sh`, or accept that the apply runs right after the merge.

**The apply job is skipped**
Expected when the plan has no changes (`has_changes=false`).

**`Resource not accessible by integration` when posting the plan comment**
The workflow needs `pull-requests: write`. Also check Settings → Actions → General → Workflow permissions.

**TFLint fails with a rate limit while downloading the ruleset**
The workflow passes `GITHUB_TOKEN` to `tflint --init`; re-run the job. Locally, export a `GITHUB_TOKEN`.
