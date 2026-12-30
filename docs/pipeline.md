# Pipeline

`azure-pipelines.yml` runs in Azure Pipelines on a Microsoft-hosted `ubuntu-24.04` agent.

| Stage | Pull request | `main` | Signs in as |
| --- | --- | --- | --- |
| Build | Yes | Yes | Nothing |
| Push | Skipped | Yes | `id-pipeline-push` |
| Plan | Yes | Yes | `id-pipeline-plan` |
| Apply | Skipped | After approval | App registration |

## Triggers

Every pull request to `main` runs the build and plan stages, and the required check always reports, even for a docs-only change. Pushes to `main` only start a run when `app/`, `infra/` or the pipeline file changed.

## Build stage

1. Builds the image for `linux/amd64`.
2. Starts it and loads `/health` and `/`. The first is what the probes use and the second is what visitors open. Also checks that it isn't running as root and that the root certificates are there.
3. Scans it with Grype, downloaded at a pinned version and checked against its SHA256. A high or critical vulnerability with a fix available fails the run.
4. Saves the image as an artifact.

## Push stage

- Only runs on `main`, through `sc-secure-app-push-tf`.
- Tags the image with Git's hash of the `app/` folder. If that tag is already in the registry, the existing image is used. A change to the Terraform alone doesn't release a new image.
- Passes the image's digest to the plan stage.

The push has its own stage because Azure DevOps runs a service connection's checks before any stage that uses it. In the build stage, the branch check would stop every pull request.

## Plan stage

1. Downloads Terraform at a pinned version and checks it against its SHA256.
2. Signs in to Azure with `AzureCLI@2` through the read-only `sc-secure-app-plan-tf` service connection.
3. Runs `terraform init`, `fmt -check`, `validate` and `plan`.
4. Publishes the plan as an artifact.

On `main` it plans with the digest that was just pushed. A pull request hasn't pushed anything, and it plans with the image that's running at the time. Its plan shows the infrastructure change on its own.

The stage has its own `condition`. By default a stage is skipped if one it depends on was skipped, and Push is always skipped on a pull request.

The plan runs with `-lock=false`. Taking the state lock is a write, and this identity can only read. The apply still locks.

## Apply stage

- Only runs on `main`, never on a pull request.
- A deployment job on the `prod` environment, which waits for my approval.
- Signs in through `sc-secure-app-tf`, which has a branch control check allowing `refs/heads/main` only.
- Reads the Cloudflare edit token from Key Vault and masks it in the logs.
- Applies the saved plan from the plan stage, so what I reviewed is what runs.

## Identity

All three service connections use workload identity federation. Azure DevOps gets a short-lived token, and Entra ID trusts it through a federated credential. None has a client secret.

| | Plan | Push | Apply |
| --- | --- | --- | --- |
| Service connection | `sc-secure-app-plan-tf` | `sc-secure-app-push-tf` | `sc-secure-app-tf` |
| Identity | Managed identity `id-pipeline-plan` | Managed identity `id-pipeline-push` | App registration |
| `rg-secure-app-tf` | Reader, and a custom role for `listSecrets` on container apps and jobs | None | Contributor, and one role it can grant (below) |
| Registry | Settings only | Reader, Container Registry Repository Writer | Settings only |
| `tfstate` container | Storage Blob Data Reader | None | Storage Blob Data Contributor |
| Key Vault | None | None | Key Vault Secrets User on `cloudflare-edit-token` |
| Cloudflare token | DNS Read, Zone Settings Read | None | DNS Edit, Zone Settings Edit |
| Can run from | Any branch or pull request | `main` | `main`, after approval |

A pull request runs its own copy of `azure-pipelines.yml`, and anyone who can open one can change what the build and plan stages do. The branch checks are set on the service connections in Azure DevOps, where a pull request can't edit them.

Contributor can't create role assignments. The apply identity also has Role Based Access Control Administrator on the resource group, with a condition: it can only grant or remove Container Registry Repository Reader, and only for the app's identity.

## Variables

Every Terraform variable except `app_image` is in the `vg-secure-app-tf` variable group and mapped into the job as `TF_VAR_...`. A variable missing from the group isn't left empty. The literal text `$(name)` gets passed instead, so each new variable needs adding to the group. `app_image` is worked out on each run and refuses an empty value or a leftover placeholder.

`cloudflare_read_token` is a secret variable, mapped to `CLOUDFLARE_API_TOKEN` in the plan stage only. The edit token isn't in the group. Both tokens are limited to one zone.

## Rolling back

The [runbook](runbook.md) has the commands. I copy the last good revision by hand to get the page back, then revert the pull request. Until the revert is merged, any other merge would release the fault again.

After the revert, `app/` has the same Git hash as before and the push stage reuses the image that's already in the registry. The plan on `main` then shows no changes, which confirms the code matches what's running. A pull request's plan can't show that, because it plans with the running image.