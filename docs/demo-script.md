# Demo script (about 15 minutes)

Trainer's script for the live demo block of the training. It follows the five steps on the slide "Demo: one change, from the laptop to the target, in five steps".

## Before the session

- [ ] Website shows the default message `Hello from Terraform!`
- [ ] `main` is clean, no open pull requests, no running workflows
- [ ] Terminal font large, dark theme, terminal and browser side by side
- [ ] Browser tabs open: the repository, the Actions tab, the website, the state storage account in the Azure portal
- [ ] `az login` and `gh auth status` done; `export ARM_SUBSCRIPTION_ID=...` in the terminal
- [ ] `terraform init -backend-config=backend.hcl` already run in `infra/` (provider download takes time)
- [ ] Fallback screenshots at hand

## Step 1: Local (3 min)

```bash
cd infra
terraform plan
```

Talking points:
- The plan compares **code, state and reality**. Right now it says `No changes.`: Azure matches the code.
- Show `main.tf`: four resources, no credentials, no subscription ID in the code.

Show the state:

```bash
terraform state list
terraform output website_urls
```

Open the website. Then show the state file in the Azure portal (storage account → container `tfstate` → `demo.tfstate`): "This is Terraform's memory. It lives centrally, locked and versioned, not on my laptop."

Optional, if the audience has never seen it: change `message` locally, run `terraform plan`, point at the diff, then revert with `git checkout terraform.tfvars`. Do **not** apply locally; the change should go through the pipeline.

## Step 2: Git (2 min)

```bash
git switch -c change-message
```

Edit `infra/terraform.tfvars`:

```hcl
message = "Hello, IaC training!"
```

```bash
git commit -am "Change website message"
git push -u origin change-message
gh pr create --fill
```

Talking points:
- Nobody pushes to `main` directly; branch protection enforces this.
- The pull request is the place for review, discussion and history.

## Step 3: Plan on the pull request (4 min)

Open the pull request in the browser, then the running checks.

Talking points while it runs:
- A fresh GitHub-hosted VM (`ubuntu-latest`) per job, thrown away afterwards.
- **OIDC login:** show the workflow file: `id-token: write` and the `ARM_*` variables. "There is no secret in this repository. Azure trusts GitHub's token for exactly this repository and this kind of run."
- Steps: fmt → init → validate → tflint → plan.

When the plan comment appears:
- Read the summary line aloud.
- Expand the plan: only the `index.html` blob changes. Point out the symbols: `+` create, `~` update in place, `-` destroy, `-/+` replace.
- "This comment is what the reviewer approves."

## Step 4: Review and merge (1 min)

Merge the pull request (squash merge). Talking point: in a real team, a colleague approves first.

## Step 5: Apply (4 min)

Open the Actions tab: the run on `main` plans again, then the `apply` job waits.

> Without required reviewers (private repository without GitHub Enterprise) the apply job does not wait; it runs right after the plan. Then explain the approval gate on the slide while the apply runs.

Talking points:
- The **environment gate**: a person confirms before anything changes in "production".
- Click **Review deployments → Approve**.
- The apply job downloads the saved plan and applies exactly that.

When it is done, reload the website. Then:

```bash
git switch main && git pull
```

Closing line: "From a text change to running infrastructure, every step reviewed, logged and repeatable, and nobody clicked in the portal."

## Optional extras (if time allows)

**Drift.** In the Azure portal, add a tag `changed_by = portal` to the website storage account. Run the `drift-detection` workflow manually (`gh workflow run drift-detection`). It turns red and shows the difference. The next apply would remove the tag.

**A failing check.** Break the formatting (indent a line in `main.tf` wrongly), push to a branch, open a PR: the `Format check` step fails, merging is blocked.

**A replacement.** Change `replication_type = "GRS"` in `terraform.tfvars` and run `terraform plan` locally. Discuss what the plan shows for the storage account and why reading `-/+` lines matters before any apply.

## Fallback (network or Azure down)

- Show the screenshots of each step.
- Open a previous successful run in the Actions tab: plan output, approval, apply log are all still there.
- Walk through the workflow file and the plan comment of an earlier pull request.

## Reset after the session

```bash
git switch -c reset-message
# set message back to "Hello from Terraform!" in infra/terraform.tfvars
git commit -am "Reset demo message"
git push -u origin reset-message
gh pr create --fill
```

Merge, approve, check the website. Delete merged branches:

```bash
git switch main && git pull
git branch -D change-message reset-message
```

Remove any portal tag you added for the drift demo and confirm the drift workflow is green again.
