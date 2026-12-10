#!/usr/bin/env bash
#
# Removes everything the demo created in Azure:
#   - the demo resource group(s) rg-<prefix>-* (everything Terraform deployed)
#   - the identity's role assignment on the subscription
#   - the state resource group (state storage account and managed identity)
#
# Optionally (--github) also removes the repository variables and the
# "production" environment. The repository itself is never deleted.
#
# Tip: run "terraform destroy" first if you want to see what goes away.
#
# Usage:
#   ./bootstrap/teardown.sh [--github]

set -euo pipefail

GITHUB_REPO="${GITHUB_REPO:-anwendt/terraform-azure-iac-training}"
PREFIX="${PREFIX:-iacdemo}"
STATE_RG="rg-${PREFIX}-tfstate"
IDENTITY_NAME="id-${PREFIX}-github"

CLEAN_GITHUB="false"
if [ "${1:-}" = "--github" ]; then
  CLEAN_GITHUB="true"
fi

info() { printf '    %s\n' "$*"; }

az account show >/dev/null 2>&1 || { echo "Not logged in to Azure. Run: az login" >&2; exit 1; }
SUBSCRIPTION_ID="${SUBSCRIPTION_ID:-$(az account show --query id -o tsv)}"
az account set --subscription "$SUBSCRIPTION_ID"

DEMO_RGS="$(az group list \
  --query "[?starts_with(name, 'rg-${PREFIX}-') && name != '${STATE_RG}'].name" --output tsv)"

echo
echo "Subscription: $(az account show --query name -o tsv) ($SUBSCRIPTION_ID)"
echo "The following resource groups will be DELETED with everything in them:"
for rg in $DEMO_RGS; do info "$rg"; done
if az group exists --name "$STATE_RG" | grep -q true; then info "$STATE_RG (Terraform state and identity)"; fi
if [ "$CLEAN_GITHUB" = "true" ]; then
  echo "GitHub: variables and environment 'production' in $GITHUB_REPO"
fi
echo
read -r -p "Type the prefix '${PREFIX}' to confirm: " answer
[ "$answer" = "$PREFIX" ] || { echo "Aborted."; exit 0; }

# Remove the subscription-scope role assignment explicitly; otherwise it stays
# behind as an "unknown principal" after the identity is deleted.
PRINCIPAL_ID="$(az identity show --name "$IDENTITY_NAME" --resource-group "$STATE_RG" \
  --query principalId --output tsv 2>/dev/null || true)"
if [ -n "$PRINCIPAL_ID" ]; then
  az role assignment delete --assignee "$PRINCIPAL_ID" --scope "/subscriptions/${SUBSCRIPTION_ID}" \
    --output none 2>/dev/null || true
  info "Removed role assignments of $IDENTITY_NAME on the subscription"
fi

for rg in $DEMO_RGS; do
  az group delete --name "$rg" --yes --output none
  info "Deleted $rg"
done

if az group exists --name "$STATE_RG" | grep -q true; then
  az group delete --name "$STATE_RG" --yes --output none
  info "Deleted $STATE_RG"
fi

if [ "$CLEAN_GITHUB" = "true" ]; then
  for var in AZURE_CLIENT_ID AZURE_TENANT_ID AZURE_SUBSCRIPTION_ID; do
    gh variable delete "$var" --repo "$GITHUB_REPO" 2>/dev/null || true
  done
  gh api --method DELETE "repos/${GITHUB_REPO}/environments/production" 2>/dev/null || true
  info "Removed GitHub variables and environment"
fi

echo
echo "Teardown complete. infra/backend.hcl now points to a deleted storage account;"
echo "run bootstrap/bootstrap.sh again before the next demo."
