# Architecture

## Components

```mermaid
flowchart TB
    subgraph laptop["Laptop"]
        dev["Developer<br/>git, terraform, az"]
    end

    subgraph github["GitHub"]
        repo["Repository<br/>anwendt/terraform-azure-iac-training"]
        actions["Actions<br/>terraform.yml, drift.yml"]
        env["Environment<br/>production (required reviewer)"]
        runner["GitHub-hosted runner<br/>ubuntu-latest"]
    end

    subgraph azure["Azure"]
        entra["Microsoft Entra ID"]
        subgraph staterg["rg-iacdemo-tfstate"]
            mi["Managed identity<br/>id-iacdemo-github<br/>+ federated credentials"]
            sa[("Storage account<br/>tfstate container")]
        end
        subgraph demorg["rg-iacdemo-demo"]
            web["Storage account<br/>static website"]
        end
    end

    dev -- "push, pull request" --> repo
    repo --> actions --> runner
    env -. "approval" .-> runner
    runner -- "OIDC token exchange" --> entra
    entra -. "trusts" .-> mi
    runner -- "state + lease lock" --> sa
    runner -- "create / update" --> web
    dev -. "local runs via az login" .-> sa
```

| Component | Created by | Purpose |
|---|---|---|
| `rg-iacdemo-tfstate` | bootstrap | everything the pipeline needs before Terraform can run |
| State storage account | bootstrap | remote state with versioning, soft delete, locking |
| Managed identity `id-iacdemo-github` | bootstrap | the Azure identity of the pipeline |
| Federated credentials | bootstrap | which GitHub runs may use the identity |
| `rg-iacdemo-demo` + website storage account | Terraform | the demo workload |

The bootstrap resources sit outside Terraform on purpose: Terraform cannot store its state in a storage account it is about to create (the chicken-and-egg problem). In larger setups, a separate "bootstrap" Terraform configuration with local state usually creates them.

## Authentication: OIDC instead of secrets

```mermaid
sequenceDiagram
    participant W as Workflow job
    participant G as GitHub OIDC provider
    participant E as Microsoft Entra ID
    participant A as Azure Resource Manager

    W->>G: Request ID token (permission id-token: write)
    G-->>W: Signed JWT, subject e.g. repo:anwendt/terraform-azure-iac-training:pull_request
    W->>E: Exchange JWT for access token (client ID of the managed identity)
    E->>E: Check issuer, audience and subject against federated credentials
    E-->>W: Access token, valid about one hour
    W->>A: terraform plan / apply with the access token
```

Why this matters:

- **Nothing to leak.** There is no client secret in GitHub. The repository variables are IDs, not credentials.
- **Nothing to rotate.** Tokens are short-lived and issued per job.
- **Narrow trust.** Azure accepts a token only if its subject matches a federated credential exactly:

| Federated credential | Subject | Used by |
|---|---|---|
| `github-pull-request` | `repo:anwendt/terraform-azure-iac-training:pull_request` | plan on pull requests |
| `github-main` | `repo:anwendt/terraform-azure-iac-training:ref:refs/heads/main` | plan on `main`, drift detection |
| `github-env-production` | `repo:anwendt/terraform-azure-iac-training:environment:production` | apply |

Each of these exists twice. GitHub sends the subject either in the classic form shown above or in the **immutable** form with numeric IDs, for example `repo:anwendt@26227340/terraform-azure-iac-training@1490553635:pull_request`. Newer repositories use the immutable form; it also keeps working after a rename. The bootstrap registers both (`github-pull-request` and `github-pull-request-id`, and so on), so it works either way.

A workflow in another repository, a fork, or another branch gets no access.

Terraform picks this up through environment variables: `ARM_USE_OIDC=true`, `ARM_CLIENT_ID`, `ARM_TENANT_ID`, `ARM_SUBSCRIPTION_ID`. Both the azurerm provider and the azurerm backend read them.

## Terraform state

- **Location:** container `tfstate`, blob `demo.tfstate` in the state storage account
- **Access:** Entra ID (`use_azuread_auth = true`), so no storage account keys are used for the state; the identity and your user have *Storage Blob Data Contributor*
- **Locking:** Terraform takes a blob lease during plan and apply; a second run waits or fails instead of corrupting the state
- **Recovery:** blob versioning and 7 days of soft delete

The state can contain sensitive values in plain text. Treat read access to the state account like read access to the infrastructure itself.

## Security choices and their limits

| Choice | Why | Limit in this demo |
|---|---|---|
| OIDC with federated credentials | no long-lived secrets | Contributor on the whole subscription by default; use `ROLE_SCOPE=resource-group` to narrow it |
| Required reviewer on `production` | human gate before apply | one reviewer, who may approve their own change (fine for a demo, not for production) |
| Branch protection on `main` | every change through a PR with a green plan | 0 required approvals, so a single trainer can merge |
| Saved plan applied | apply = reviewed plan | plan on `main` is re-created after merge; reviewers approve that plan in the environment gate |
| Website storage account | HTTPS only, TLS 1.2, no public containers | static website endpoint is public by design; blob upload uses the account key (Contributor can read keys) |

## Self-hosted runner variant

The training slides also explain self-hosted runners. To switch this repository to one:

1. Register a runner for the repository (Settings → Actions → Runners), ideally ephemeral, inside the network that can reach your targets.
2. Change `runs-on: ubuntu-latest` to the runner's labels, for example `runs-on: [self-hosted, linux, iac]`.
3. Make sure the runner has Terraform and the Azure endpoints in reach. OIDC works the same way; alternatively, use a managed identity on the runner VM.

Nothing else in the workflows needs to change.
