# Pipeline

Two workflows live in `.github/workflows/`:

| Workflow | File | Trigger |
|---|---|---|
| terraform | `terraform.yml` | pull request to `main`, push to `main` (only when `infra/**` or the workflow changes), manual |
| drift-detection | `drift.yml` | weekdays 05:17 UTC, manual |

## terraform.yml

```mermaid
flowchart LR
    pr["Pull request"] --> plan1["plan job<br/>fmt · init · validate · tflint · plan"] --> comment["Plan comment<br/>on the PR"]
    push["Push to main"] --> plan2["plan job<br/>same steps + upload tfplan"] --> gate{"changes?"}
    gate -- "no" --> done["done"]
    gate -- "yes" --> approve["environment production<br/>waits for approval"] --> apply["apply job<br/>apply saved tfplan"]
```

### Job `plan`

| Step | Command | Fails when |
|---|---|---|
| Format check | `terraform fmt -check -recursive` | code is not formatted (fix: `terraform fmt -recursive`) |
| Init | `terraform init -backend-config=backend.hcl` | backend not reachable, no permission on state |
| Validate | `terraform validate` | syntax or reference errors |
| Lint | `tflint` | provider-specific mistakes, e.g. invalid SKUs, unused variables |
| Plan | `terraform plan -detailed-exitcode -out=tfplan` | Azure API errors, missing permissions |

`-detailed-exitcode` returns 2 when there are changes. The job turns this into the output `has_changes`, so the apply job only starts (and only asks for approval) when there is something to apply.

On pull requests, the plan is posted as **one** comment. Later pushes to the same PR update that comment instead of adding new ones. The comment starts with the summary line (`Plan: 1 to add, 0 to change, 0 to destroy`) and folds the full plan into a `<details>` block.

On `main`, the plan file `tfplan` is uploaded as an artifact (kept for 5 days).

### Job `apply`

Runs only on `main`, only when the plan has changes, and only after a required reviewer approves the `production` environment. It downloads the `tfplan` artifact and runs `terraform apply tfplan`:

- No new plan is computed. The apply does exactly what the reviewed plan says.
- If the state changed between plan and apply (another run, a manual change), Terraform stops with `Saved plan is stale`. Re-run the workflow to get a fresh plan.

### Concurrency

`concurrency: terraform-${{ github.ref }}` with `cancel-in-progress: false` makes runs on the same branch queue instead of overlapping. Terraform's state lock is the second line of defence.

### Authentication

The workflow requests an OIDC token (`permissions: id-token: write`) and passes the IDs to Terraform as `ARM_*` environment variables. See [architecture.md](architecture.md#authentication-oidc-instead-of-secrets).

## drift.yml

Runs `terraform plan -detailed-exitcode` against `main` with `-lock=false` (read only):

| Exit code | Meaning | Result |
|---|---|---|
| 0 | Azure matches the code | green, summary "No drift" |
| 2 | Azure differs from the code | red, plan in the job summary |
| 1 | error | red, log shows the error |

To demonstrate it: change a tag on the website storage account in the Azure portal, then run the workflow manually.

## Versions

- Terraform: latest 1.x (`terraform_version: "<2.0.0"`). For production pipelines pin an exact version and upgrade through a pull request.
- Providers: pinned by `versions.tf` (`~> 4.0`) and exactly by `.terraform.lock.hcl`.
- Actions: major versions (`@v4`); Dependabot proposes updates monthly. For stricter supply-chain security, pin actions to a full commit SHA.

## Running the same checks locally

```bash
cd infra
terraform fmt -recursive
terraform init -backend-config=backend.hcl
terraform validate
tflint --init && tflint
terraform plan
```
