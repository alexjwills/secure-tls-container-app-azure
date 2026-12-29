#!/usr/bin/env bash
# Creates what the pipeline needs to release the app: an identity that can only push images, and the apply identity's right to grant the app its pull role.
# Run once by an Owner, after scripts/create-pipeline-access.sh and once the registry exists.
#
# ISSUER and SUBJECT come from the draft service connection sc-secure-app-push-tf in Azure DevOps:
#   ISSUER="..." SUBJECT="..." bash scripts/create-release-access.sh
# Afterwards, add branch control for refs/heads/main to that connection.
set -euo pipefail

: "${ISSUER:?copy it from the draft service connection}"
: "${SUBJECT:?copy it from the draft service connection}"

LOCATION="uksouth"
APP_RG="rg-secure-app-tf"
APP_IDENTITY="id-secure-app-tf"
SECRETS_RG="rg-secure-app-secrets"
PUSH_IDENTITY="id-pipeline-push"
REGISTRY="crsecureappajwtf"

APP_RG_ID=$(az group show --name "$APP_RG" --query id -o tsv)
REGISTRY_ID=$(az acr show --name "$REGISTRY" --query id -o tsv)
APP=$(az identity show --name "$APP_IDENTITY" --resource-group "$APP_RG" --query principalId -o tsv)
PULL_ROLE=$(az role definition list --name "Container Registry Repository Reader" --query "[].name" -o tsv)
APPLY=$(az role assignment list --scope "$APP_RG_ID" --role Contributor \
  --query "[?principalType=='ServicePrincipal'].principalId" -o tsv)
if [ "$(grep -c . <<<"$APPLY")" -ne 1 ]; then
  echo "Expected one service principal with Contributor on $APP_RG" >&2
  exit 1
fi

# The apply identity can grant or remove one role, for one identity. Without the condition it could make itself Owner.
ROLE_ID="Microsoft.Authorization/roleAssignments:RoleDefinitionId"
PRINCIPAL_ID="Microsoft.Authorization/roleAssignments:PrincipalId"
CONDITION="((!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})) OR (@Request[$ROLE_ID] ForAnyOfAnyValues:GuidEquals {$PULL_ROLE} AND @Request[$PRINCIPAL_ID] ForAnyOfAnyValues:GuidEquals {$APP})) AND ((!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})) OR (@Resource[$ROLE_ID] ForAnyOfAnyValues:GuidEquals {$PULL_ROLE} AND @Resource[$PRINCIPAL_ID] ForAnyOfAnyValues:GuidEquals {$APP}))"
az role assignment create --assignee-object-id "$APPLY" --assignee-principal-type ServicePrincipal \
  --role "Role Based Access Control Administrator" --scope "$APP_RG_ID" \
  --condition "$CONDITION" --condition-version 2.0 -o none

# Push identity. Writer covers the images. Reader lets the CLI find the registry, and doesn't reach the images.
az identity create --name "$PUSH_IDENTITY" --resource-group "$SECRETS_RG" --location "$LOCATION" -o none
PUSH=$(az identity show --name "$PUSH_IDENTITY" --resource-group "$SECRETS_RG" --query principalId -o tsv)
echo "Waiting for the new identity to reach the rest of Azure"
sleep 60
for ROLE in "Reader" "Container Registry Repository Writer"; do
  az role assignment create --assignee-object-id "$PUSH" --assignee-principal-type ServicePrincipal \
    --role "$ROLE" --scope "$REGISTRY_ID" -o none
done

# Trusts one service connection and nothing else
az identity federated-credential create --name ado-sc-secure-app-push --identity-name "$PUSH_IDENTITY" \
  --resource-group "$SECRETS_RG" --issuer "$ISSUER" --subject "$SUBJECT" \
  --audiences api://AzureADTokenExchange -o none

echo "Done. Client ID for the service connection:"
az identity show --name "$PUSH_IDENTITY" --resource-group "$SECRETS_RG" --query clientId -o tsv
