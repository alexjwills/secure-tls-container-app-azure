# Pipeline

`azure-pipelines.yml` runs in Azure Pipelines on a Microsoft-hosted `ubuntu-24.04` agent.

## Triggers

Every pull request to `main` runs the plan stage, so the required check always reports, even for a docs-only change. Pushes to `main` only start a run when `infra/` or the pipeline file changed.

## Plan stage

1. Downloads Terraform at a pinned version and checks it against its SHA256.
2. Signs in to Azure with `AzureCLI@2` through the `sc-secure-app-tf` service connection.
3. Runs `terraform init`, `fmt -check`, `validate` and `plan`.
4. Publishes the plan as an artifact.

## Apply stage

- Only runs on `main`, never on a pull request.
- A deployment job on the `prod` environment, which waits for my approval.
- Applies the saved plan from the plan stage, so what I reviewed is what runs.

## Identity

The service connection uses workload identity federation. Azure DevOps gets a short-lived token, and Entra ID trusts it through a federated credential on an app registration that has no client secret.

The app registration has:

- Contributor on `rg-secure-app-tf`
- Storage Blob Data Contributor on the `tfstate` container, for remote state

## Variables

Every Terraform variable is in the `vg-secure-app-tf` variable group and mapped into the job as `TF_VAR_...`. A variable missing from the group isn't left empty. The literal text `$(name)` gets passed instead, so each new variable needs adding to the group.

The Cloudflare token is a secret variable, mapped to `CLOUDFLARE_API_TOKEN`. It's scoped to one zone with DNS Edit and Zone Settings Edit, and it's never printed.
