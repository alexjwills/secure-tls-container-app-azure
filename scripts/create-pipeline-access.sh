#!/usr/bin/env bash
# Creates what the pipeline needs before it can run: the Key Vault for the Cloudflare edit token, and the read-only identity for terraform plan.
# Run once by an Owner, after infra/ has been applied. The pipeline can't create these, because they are what it signs in with.
#
# ISSUER and SUBJECT come from the draft service connection sc-secure-app-plan-tf in Azure DevOps:
#   ISSUER="..." SUBJECT="..." bash scripts/create-pipeline-access.sh
set -euo pipefail

: "${ISSUER:?copy it from the draft service connection}"
: "${SUBJECT:?copy it from the draft service connection}"

LOCATION="uksouth"
APP_RG="rg-secure-app-tf"
WORKSPACE="log-secure-app-tf"
SECRETS_RG="rg-secure-app-secrets"
VAULT="kv-secure-app-ajw"
SECRET="cloudflare-edit-token"
PLAN_IDENTITY="id-pipeline-plan"
PLAN_ROLE="Container Apps Plan Reader"
STATE_RG="rg-tfstate-tf"
STATE_ACCOUNT="sttfstateajwtf"

APP_RG_ID=$(az group show --name "$APP_RG" --query id -o tsv)
STATE_ID=$(az storage account show --resource-group "$STATE_RG" --name "$STATE_ACCOUNT" --query id -o tsv)

# Vault, in its own resource group so destroying the app can't take it too
az provider register --namespace Microsoft.KeyVault --wait
az provider register --namespace Microsoft.Insights --wait
az group create --name "$SECRETS_RG" --location "$LOCATION" --tags project=secure-tls-app -o none
az keyvault create --name "$VAULT" --resource-group "$SECRETS_RG" --location "$LOCATION" \
  --enable-rbac-authorization true --retention-days 7 -o none
VAULT_ID=$(az keyvault show --name "$VAULT" --query id -o tsv)

# Audit log of every read and write. Off by default.
WORKSPACE_ID=$(az monitor log-analytics workspace show --resource-group "$APP_RG" --workspace-name "$WORKSPACE" --query id -o tsv)
az monitor diagnostic-settings create --name kv-audit --resource "$VAULT_ID" --workspace "$WORKSPACE_ID" \
  --export-to-resource-specific true --logs '[{"category":"AuditEvent","enabled":true}]' -o none

# Owner covers the vault but not the secrets in it, so I need a data role to set them
ME=$(az ad signed-in-user show --query id -o tsv)
az role assignment create --assignee-object-id "$ME" --assignee-principal-type User \
  --role "Key Vault Secrets Officer" --scope "$VAULT_ID" -o none

# The apply identity can read one secret, not the vault
APPLY=$(az role assignment list --scope "$APP_RG_ID" --role Contributor \
  --query "[?principalType=='ServicePrincipal'].principalId" -o tsv)
if [ "$(grep -c . <<<"$APPLY")" -ne 1 ]; then
  echo "Expected one service principal with Contributor on $APP_RG" >&2
  exit 1
fi
az role assignment create --assignee-object-id "$APPLY" --assignee-principal-type ServicePrincipal \
  --role "Key Vault Secrets User" --scope "$VAULT_ID/secrets/$SECRET" -o none

# Plan identity: reads the app's resources and the state, changes nothing
az identity create --name "$PLAN_IDENTITY" --resource-group "$SECRETS_RG" --location "$LOCATION" -o none
PLAN=$(az identity show --name "$PLAN_IDENTITY" --resource-group "$SECRETS_RG" --query principalId -o tsv)

# azurerm calls listSecrets when it refreshes a container app or job, and Reader doesn't include it
az role definition create -o none --role-definition "{
  \"Name\": \"$PLAN_ROLE\",
  \"Description\": \"Lets terraform plan refresh container apps and jobs. Use with Reader.\",
  \"Actions\": [
    \"Microsoft.App/containerApps/listSecrets/action\",
    \"Microsoft.App/jobs/listSecrets/action\"
  ],
  \"AssignableScopes\": [\"$APP_RG_ID\"]
}"
echo "Waiting for the new role and identity to reach the rest of Azure"
sleep 60

for ROLE in "Reader" "$PLAN_ROLE"; do
  az role assignment create --assignee-object-id "$PLAN" --assignee-principal-type ServicePrincipal \
    --role "$ROLE" --scope "$APP_RG_ID" -o none
done
az role assignment create --assignee-object-id "$PLAN" --assignee-principal-type ServicePrincipal \
  --role "Storage Blob Data Reader" --scope "$STATE_ID/blobServices/default/containers/tfstate" -o none

# Trusts one service connection and nothing else
az identity federated-credential create --name ado-sc-secure-app-plan --identity-name "$PLAN_IDENTITY" \
  --resource-group "$SECRETS_RG" --issuer "$ISSUER" --subject "$SUBJECT" \
  --audiences api://AzureADTokenExchange -o none

echo "Done. Client ID for the service connection:"
az identity show --name "$PLAN_IDENTITY" --resource-group "$SECRETS_RG" --query clientId -o tsv
echo "Now set $SECRET in $VAULT by hand. Its value isn't kept in this repo or in Terraform state."
