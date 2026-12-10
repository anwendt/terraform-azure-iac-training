#!/usr/bin/env bash
#
# One-time setup for the training demo. Safe to re-run.
#
# Creates in Azure:
#   - resource group + storage account + container for the Terraform state
#   - a user-assigned managed identity that GitHub Actions logs in as (OIDC)
#   - federated credentials for pull requests, main and the production environment
#   - role assignments for the identity (and for you, to run Terraform locally)
#
# Configures in GitHub:
#   - repository variables AZURE_CLIENT_ID, AZURE_TENANT_ID, AZURE_SUBSCRIPTION_ID
#   - environment "production" with you as required reviewer
#   - branch protection on main (pull request + green "plan" check)
#
# Writes infra/backend.hcl for "terraform init -backend-config=backend.hcl".
#
# Usage:
#   ./bootstrap/bootstrap.sh            # asks for confirmation
#   ./bootstrap/bootstrap.sh --yes      # no confirmation
#
# Settings (environment variables, all optional):
#   GITHUB_REPO      default: anwendt/terraform-azure-iac-training
#   SUBSCRIPTION_ID  default: current "az account show" subscription
#   LOCATION         default: westeurope
#   PREFIX           default: iacdemo (must match "prefix" in infra/terraform.tfvars)
#   REVIEWER         default: the GitHub user you are logged in as with gh
#   ROLE_SCOPE       "subscription" (default) or "resource-group"

set -euo pipefail

GITHUB_REPO="${GITHUB_REPO:-anwendt/terraform-azure-iac-training}"
LOCATION="${LOCATION:-westeurope}"
PREFIX="${PREFIX:-iacdemo}"
ROLE_SCOPE="${ROLE_SCOPE:-subscription}"
ENVIRONMENT_NAME="production"
DEMO_ENVIRONMENT="demo"   # must match "environment" in infra/terraform.tfvars

STATE_RG="rg-${PREFIX}-tfstate"
STATE_CONTAINER="tfstate"
STATE_KEY="demo.tfstate"
IDENTITY_NAME="id-${PREFIX}-github"
DEMO_RG="rg-${PREFIX}-${DEMO_ENVIRONMENT}"
OIDC_ISSUER="https://token.actions.githubusercontent.com"
OIDC_AUDIENCE="api://AzureADTokenExchange"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
BACKEND_FILE="${REPO_ROOT}/infra/backend.hcl"

AUTO_YES="false"
if [ "${1:-}" = "--yes" ] || [ "${1:-}" = "-y" ]; then
  AUTO_YES="true"
fi

log()  { printf '\n==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '\n!!  %s\n' "$*" >&2; }
fail() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

require() {
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || fail "'$cmd' is not installed."
  done
}

# ---------------------------------------------------------------------------
log "Checking prerequisites"
require az gh openssl

az account show >/dev/null 2>&1 || fail "Not logged in to Azure. Run: az login"
gh auth status >/dev/null 2>&1 || fail "Not logged in to GitHub. Run: gh auth login"

[[ "$PREFIX" =~ ^[a-z0-9]{3,8}$ ]] || fail "PREFIX must be 3 to 8 lowercase letters or digits."

SUBSCRIPTION_ID="${SUBSCRIPTION_ID:-$(az account show --query id -o tsv)}"
az account set --subscription "$SUBSCRIPTION_ID"
TENANT_ID="$(az account show --query tenantId -o tsv)"
SUBSCRIPTION_NAME="$(az account show --query name -o tsv)"
REVIEWER="${REVIEWER:-$(gh api user --jq .login)}"

gh repo view "$GITHUB_REPO" >/dev/null 2>&1 \
  || fail "GitHub repository $GITHUB_REPO not found. Create and push it first (see docs/setup.md)."

if [ "$ROLE_SCOPE" = "resource-group" ]; then
  ROLE_SCOPE_ID="/subscriptions/${SUBSCRIPTION_ID}/resourceGroups/${DEMO_RG}"
else
  ROLE_SCOPE_ID="/subscriptions/${SUBSCRIPTION_ID}"
fi

cat <<EOF

This will set up the following:

  Azure subscription   ${SUBSCRIPTION_NAME} (${SUBSCRIPTION_ID})
  Location             ${LOCATION}
  State resource group ${STATE_RG}
  Managed identity     ${IDENTITY_NAME}
  Contributor scope    ${ROLE_SCOPE_ID}
  GitHub repository    ${GITHUB_REPO}
  Required reviewer    ${REVIEWER} (environment "${ENVIRONMENT_NAME}")

EOF

if [ "$AUTO_YES" != "true" ]; then
  read -r -p "Continue? [y/N] " answer
  case "$answer" in
    y|Y|yes|YES) ;;
    *) echo "Aborted."; exit 0 ;;
  esac
fi

# ---------------------------------------------------------------------------
log "Registering resource providers (Terraform is told not to do this itself)"
for ns in Microsoft.Storage Microsoft.ManagedIdentity; do
  info "$ns"
  az provider register --namespace "$ns" --wait --output none
done

# ---------------------------------------------------------------------------
log "Terraform state backend"
az group create \
  --name "$STATE_RG" \
  --location "$LOCATION" \
  --tags purpose=iac-training managed_by=bootstrap \
  --output none
info "Resource group $STATE_RG"

# Reuse the state account if it already exists (it is tagged role=tfstate).
STATE_SA="$(az storage account list --resource-group "$STATE_RG" \
  --query "[?tags.role=='tfstate'] | [0].name" --output tsv)"

if [ -z "$STATE_SA" ]; then
  STATE_SA="st${PREFIX}tf$(openssl rand -hex 3)"
  az storage account create \
    --name "$STATE_SA" \
    --resource-group "$STATE_RG" \
    --location "$LOCATION" \
    --sku Standard_LRS \
    --kind StorageV2 \
    --min-tls-version TLS1_2 \
    --https-only true \
    --allow-blob-public-access false \
    --tags role=tfstate purpose=iac-training managed_by=bootstrap \
    --output none
  info "Created storage account $STATE_SA"
else
  info "Reusing storage account $STATE_SA"
fi

# Versioning and soft delete: a broken or deleted state file can be restored.
az storage account blob-service-properties update \
  --account-name "$STATE_SA" \
  --resource-group "$STATE_RG" \
  --enable-versioning true \
  --enable-delete-retention true \
  --delete-retention-days 7 \
  --output none
info "Blob versioning and soft delete enabled"

# Management-plane call, so no data-plane role is needed yet.
if [ "$(az storage container-rm exists --storage-account "$STATE_SA" --resource-group "$STATE_RG" \
      --name "$STATE_CONTAINER" --query exists --output tsv)" != "true" ]; then
  az storage container-rm create \
    --storage-account "$STATE_SA" \
    --resource-group "$STATE_RG" \
    --name "$STATE_CONTAINER" \
    --output none
  info "Created container $STATE_CONTAINER"
else
  info "Container $STATE_CONTAINER exists"
fi

STATE_SA_ID="$(az storage account show --name "$STATE_SA" --resource-group "$STATE_RG" --query id --output tsv)"

# ---------------------------------------------------------------------------
log "Managed identity for GitHub Actions"
az identity create \
  --name "$IDENTITY_NAME" \
  --resource-group "$STATE_RG" \
  --location "$LOCATION" \
  --tags purpose=iac-training managed_by=bootstrap \
  --output none
CLIENT_ID="$(az identity show --name "$IDENTITY_NAME" --resource-group "$STATE_RG" --query clientId --output tsv)"
PRINCIPAL_ID="$(az identity show --name "$IDENTITY_NAME" --resource-group "$STATE_RG" --query principalId --output tsv)"
info "Identity $IDENTITY_NAME (client ID $CLIENT_ID)"

add_federated_credential() {
  local name="$1" subject="$2"
  if az identity federated-credential show --name "$name" \
       --identity-name "$IDENTITY_NAME" --resource-group "$STATE_RG" >/dev/null 2>&1; then
    info "Federated credential $name exists"
    return
  fi
  az identity federated-credential create \
    --name "$name" \
    --identity-name "$IDENTITY_NAME" \
    --resource-group "$STATE_RG" \
    --issuer "$OIDC_ISSUER" \
    --subject "$subject" \
    --audiences "$OIDC_AUDIENCE" \
    --output none
  info "Federated credential $name -> $subject"
}

# One credential per kind of workflow run. The subject must match exactly.
#
# GitHub uses two subject formats:
#   classic:   repo:<owner>/<repo>:...
#   immutable: repo:<owner>@<owner-id>/<repo>@<repo-id>:...
# Newer repositories send the immutable format, which also survives renames.
# We register both, so the setup works whichever format the repository uses.
GITHUB_OWNER="${GITHUB_REPO%%/*}"
GITHUB_REPO_NAME="${GITHUB_REPO#*/}"
GITHUB_OWNER_ID="$(gh api "repos/${GITHUB_REPO}" --jq .owner.id)"
GITHUB_REPO_ID="$(gh api "repos/${GITHUB_REPO}" --jq .id)"
SUBJECT_CLASSIC="repo:${GITHUB_REPO}"
SUBJECT_IMMUTABLE="repo:${GITHUB_OWNER}@${GITHUB_OWNER_ID}/${GITHUB_REPO_NAME}@${GITHUB_REPO_ID}"

for variant in classic immutable; do
  if [ "$variant" = "classic" ]; then
    base="$SUBJECT_CLASSIC"; suffix=""
  else
    base="$SUBJECT_IMMUTABLE"; suffix="-id"
  fi
  add_federated_credential "github-pull-request${suffix}"            "${base}:pull_request"
  add_federated_credential "github-main${suffix}"                    "${base}:ref:refs/heads/main"
  add_federated_credential "github-env-${ENVIRONMENT_NAME}${suffix}" "${base}:environment:${ENVIRONMENT_NAME}"
done

# ---------------------------------------------------------------------------
log "Role assignments"

assign_role() {
  local role="$1" object_id="$2" principal_type="$3" scope="$4"
  local count
  count="$(az role assignment list --assignee "$object_id" --role "$role" --scope "$scope" \
    --query 'length(@)' --output tsv 2>/dev/null || echo 0)"
  if [ "$count" != "0" ]; then
    info "$role on $(basename "$scope") already assigned"
    return
  fi
  az role assignment create \
    --assignee-object-id "$object_id" \
    --assignee-principal-type "$principal_type" \
    --role "$role" \
    --scope "$scope" \
    --output none
  info "$role on $(basename "$scope")"
}

if [ "$ROLE_SCOPE" = "resource-group" ]; then
  # With a resource-group scope, the group must exist before Terraform runs.
  az group create --name "$DEMO_RG" --location "$LOCATION" \
    --tags purpose=iac-training managed_by=bootstrap --output none
  warn "ROLE_SCOPE=resource-group: $DEMO_RG is pre-created. Import it into Terraform before the first apply:
    terraform import azurerm_resource_group.demo $ROLE_SCOPE_ID"
fi

assign_role "Contributor"                   "$PRINCIPAL_ID" "ServicePrincipal" "$ROLE_SCOPE_ID"
assign_role "Storage Blob Data Contributor" "$PRINCIPAL_ID" "ServicePrincipal" "$STATE_SA_ID"

# Your own user needs data access to the state to run Terraform locally.
USER_OBJECT_ID="$(az ad signed-in-user show --query id --output tsv 2>/dev/null || true)"
if [ -n "$USER_OBJECT_ID" ]; then
  assign_role "Storage Blob Data Contributor" "$USER_OBJECT_ID" "User" "$STATE_SA_ID"
else
  warn "Could not read the signed-in user (logged in as a service principal?). Grant yourself
    'Storage Blob Data Contributor' on $STATE_SA to run Terraform locally."
fi

# ---------------------------------------------------------------------------
log "Writing infra/backend.hcl"
cat > "$BACKEND_FILE" <<EOF
# Written by bootstrap/bootstrap.sh. Not secret, commit this file.
resource_group_name  = "${STATE_RG}"
storage_account_name = "${STATE_SA}"
container_name       = "${STATE_CONTAINER}"
key                  = "${STATE_KEY}"
use_azuread_auth     = true
subscription_id      = "${SUBSCRIPTION_ID}"
tenant_id            = "${TENANT_ID}"
EOF
info "$BACKEND_FILE"

# ---------------------------------------------------------------------------
log "GitHub repository variables"
gh variable set AZURE_CLIENT_ID       --repo "$GITHUB_REPO" --body "$CLIENT_ID"
gh variable set AZURE_TENANT_ID       --repo "$GITHUB_REPO" --body "$TENANT_ID"
gh variable set AZURE_SUBSCRIPTION_ID --repo "$GITHUB_REPO" --body "$SUBSCRIPTION_ID"
info "AZURE_CLIENT_ID, AZURE_TENANT_ID, AZURE_SUBSCRIPTION_ID"

log "GitHub environment '${ENVIRONMENT_NAME}'"
REVIEWER_ID="$(gh api "users/${REVIEWER}" --jq .id)"
if gh api --method PUT "repos/${GITHUB_REPO}/environments/${ENVIRONMENT_NAME}" --input - >/dev/null 2>&1 <<EOF
{ "reviewers": [ { "type": "User", "id": ${REVIEWER_ID} } ], "prevent_self_review": false }
EOF
then
  info "Required reviewer: ${REVIEWER}"
else
  gh api --method PUT "repos/${GITHUB_REPO}/environments/${ENVIRONMENT_NAME}" >/dev/null
  warn "Environment created WITHOUT required reviewers. In private repositories they need
    GitHub Enterprise (Pro and Team are not enough). Make the repository public and re-run this
    script, or accept that the apply job runs right after the merge without approval."
fi

log "Branch protection on main"
if gh api --method PUT "repos/${GITHUB_REPO}/branches/main/protection" --input - >/dev/null 2>&1 <<'EOF'
{
  "required_status_checks": { "strict": false, "contexts": ["plan"] },
  "enforce_admins": false,
  "required_pull_request_reviews": { "required_approving_review_count": 0 },
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false
}
EOF
then
  info "Pull request and green 'plan' check required"
else
  warn "Branch protection could not be set (private repositories need GitHub Pro, Team or
    Enterprise, and main must already exist on GitHub). The demo still works without it."
fi

# ---------------------------------------------------------------------------
cat <<EOF

Done.

  State storage account  ${STATE_SA}
  Identity client ID     ${CLIENT_ID}
  Backend config         infra/backend.hcl

Next steps:
  1. export ARM_SUBSCRIPTION_ID=${SUBSCRIPTION_ID}
  2. cd infra && terraform init -backend-config=backend.hcl
  3. terraform providers lock -platform=linux_amd64 -platform=darwin_arm64 -platform=darwin_amd64
  4. git add infra/backend.hcl infra/.terraform.lock.hcl && git commit -m "Configure backend" && git push

New role assignments can take a few minutes to become active. If the first
pipeline run fails with an authorization error, wait and re-run it.
EOF
