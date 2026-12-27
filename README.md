# secure-tls-container-app-azure

A small service on Azure Container Apps behind Cloudflare, with private PostgreSQL and Entra sign-in. I built it to cover the parts of a platform role I hadn't shown in my other repos: Azure DevOps, Cloudflare, certificates through to post-quantum key exchange, and a private database with no passwords. The infrastructure is in Terraform, apart from one certificate binding. The first stages were applied from my PC. Once the pipeline was in place, code changes went through pull requests and every apply needed a plan and my approval.

This is my own project in my own Azure subscription, not production.

## Architecture

![Request path from visitor to database](docs/images/request-path.png)

![Change path from branch to apply](docs/images/change-path.png)

Diagram sources are in `docs/diagrams/`.

## What's deployed

- A VNet with one subnet for the Container Apps environment and one delegated to PostgreSQL.
- A Container Apps environment on the Consumption workload profile, a container app with a custom domain and managed certificate, and Log Analytics.
- A user-assigned managed identity for the app, and a separate one for database admin.
- PostgreSQL flexible server with public access and password sign-in off, a private DNS zone, and two Container Apps jobs that set up and test database access.
- Cloudflare DNS records, zone settings and DNSSEC.

## Results

| Check | Result |
| --- | --- |
| Changes | From pull request #1 onwards, every apply ran in the pipeline from a saved plan, after my approval. The DNS, network, app and certificate stages before it were applied from my PC |
| Azure sign-in | Workload identity federation, no client secret. Read-only for the plan, Contributor for the apply |
| App's database access | Insert and select worked. Delete and create table were refused |
| Database exposure | No public endpoint, Entra sign-in only |
| TLS | Full (strict), TLS 1.3 minimum, managed certificate on the custom domain |
| Post-quantum | `X25519MLKEM768` between visitors and Cloudflare |
| DNSSEC | DS record published at the `.uk` registry, validated with the `ad` flag |

Setup job logs:

![Setup job creating the role, table and grants](docs/images/db-setup-logs.png)

Test job logs:

![Test job showing insert working and delete and create table refused](docs/images/db-test-logs.png)

## Usage

Changes go through Azure Pipelines. Open a pull request that touches `infra/` and the pipeline plans it. Merge, approve the run on the `prod` environment, and the saved plan is applied.

The pipeline needs two service connections, `sc-secure-app-plan-tf` for the plan and `sc-secure-app-tf` for the apply, a variable group called `vg-secure-app-tf`, and a Key Vault holding the Cloudflare edit token. `scripts/create-pipeline-access.sh` creates the vault and the plan identity. The database is off by default. Setting `database_enabled` to `true` creates it, and setting it back to `false` destroys it.

## Configuration

| Variable | Purpose | Default |
| --- | --- | --- |
| `subscription_id` | Azure subscription | none |
| `cloudflare_zone_id` | The Cloudflare zone | none |
| `cname_proxied` | Send traffic through Cloudflare's proxy | `false` |
| `database_enabled` | Create PostgreSQL and the jobs | `false` |
| `my_object_id`, `my_upn` | Me as a PostgreSQL admin | none |

The Cloudflare token is read from `CLOUDFLARE_API_TOKEN`. The plan uses a read-only token from the variable group. The apply reads one with edit rights from Key Vault.

## Layout

```
infra/                 Terraform
azure-pipelines.yml    plan and apply
scripts/               certificate inventory, and the pipeline's vault and plan identity
docs/                  detail, diagrams and screenshots
```

## Known limitations

- The plan identity can read the whole `tfstate` container and the apply identity can write to it. It holds other projects' state too. An ABAC condition would limit both to this project's file.
- The Key Vault and the plan identity sit outside Terraform, and nothing would flag a change to them. Importing them is next.
- The plan identity can list container app secrets, because the provider asks for them on every refresh. The app has none today.
- Only the visitor-to-Cloudflare leg is post-quantum. Cloudflare to Azure uses `X25519`.
- The certificate binding is one manual CLI step, because the provider can't set it.
- The Cloudflare tokens expire on 31st March 2027 and are replaced by hand.
- The pipeline checks formatting and validity, but doesn't run a linter or a security scanner yet.
- I approve my own changes. On a team, someone else would.
- The app is a placeholder. A Python app that uses the database is next.

## More detail

- [Pipeline](docs/pipeline.md)
- [Database access](docs/database.md)
- [Post-quantum](docs/post-quantum.md)
- [Findings](docs/findings.md)
- [Decisions](docs/decisions.md)
