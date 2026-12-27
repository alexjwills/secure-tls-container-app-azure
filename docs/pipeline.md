# Pipeline

`azure-pipelines.yml` runs in Azure Pipelines on a Microsoft-hosted `ubuntu-24.04` agent.

## Triggers

Every pull request to `main` runs the plan stage, so the required check always reports, even for a docs-only change. Pushes to `main` only start a run when `infra/` or the pipeline file changed.

## Plan stage

1. Downloads Terraform at a pinned version and checks it against its SHA256.
2. Signs in to Azure with `AzureCLI@2` through the read-only `sc-secure-app-plan-tf` service connection.
3. Runs `terraform init`, `fmt -check`, `validate` and `plan`.
4. Publishes the plan as an artifact.

The plan runs with `-lock=false`. Taking the state lock is a write, and this identity can only read. The apply still locks.

## Apply stage

- Only runs on `main`, never on a pull request.
- A deployment job on the `prod` environment, which waits for my approval.
- Signs in through `sc-secure-app-tf`, which has a branch control check allowing `refs/heads/main` only.
- Reads the Cloudflare edit token from Key Vault and masks it in the logs.
- Applies the saved plan from the plan stage, so what I reviewed is what runs.

## Identity

Both service connections use workload identity federation. Azure DevOps gets a short-lived token, and Entra ID trusts it through a federated credential. Neither has a client secret.

| | Plan | Apply |
| --- | --- | --- |
| Service connection | `sc-secure-app-plan-tf` | `sc-secure-app-tf` |
| Identity | Managed identity `id-pipeline-plan` | App registration |
| `rg-secure-app-tf` | Reader, and a custom role for `listSecrets` on container apps and jobs | Contributor |
| `tfstate` container | Storage Blob Data Reader | Storage Blob Data Contributor |
| Key Vault | None | Key Vault Secrets User on `cloudflare-edit-token` |
| Cloudflare token | DNS Read, Zone Settings Read | DNS Edit, Zone Settings Edit |
| Can run from | Any branch or pull request | `main`, after approval |

A pull request runs its own copy of `azure-pipelines.yml`, and anyone who can open one can change what the plan stage does. The branch check is set on the service connection in Azure DevOps, where a pull request can't edit it.

## Variables

Every Terraform variable is in the `vg-secure-app-tf` variable group and mapped into the job as `TF_VAR_...`. A variable missing from the group isn't left empty. The literal text `$(name)` gets passed instead, so each new variable needs adding to the group.

`cloudflare_read_token` is a secret variable, mapped to `CLOUDFLARE_API_TOKEN` in the plan stage only. The edit token isn't in the group. Both tokens are limited to one zone.
