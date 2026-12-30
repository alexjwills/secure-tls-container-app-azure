# secure-tls-container-app-azure

A small Python app on Azure Container Apps behind Cloudflare, with private PostgreSQL and Entra sign-in. I built it to cover the parts of a platform role I hadn't shown in my other repos: Azure DevOps, Cloudflare, certificates through to post-quantum key exchange, and a private database with no passwords. The infrastructure is in Terraform, apart from one certificate binding. The first stages were applied from my PC. Once the pipeline was in place, code changes went through pull requests and every apply needed a plan and my approval.

This is my own project in my own Azure subscription, not production.

## Architecture

![Request path from visitor to database](docs/images/request-path.png)

![Change path from branch to apply](docs/images/change-path.png)

Diagram sources are in `docs/diagrams/`.

## What's deployed

- A VNet with one subnet for the Container Apps environment and one delegated to PostgreSQL.
- A Container Apps environment on the Consumption workload profile, a container app with a custom domain and managed certificate, and Log Analytics.
- A private container registry with the admin user off. The app's image is built, scanned and pushed by the pipeline, then deployed by digest.
- A user-assigned managed identity for the app, and a separate one for database admin.
- PostgreSQL flexible server with public access and password sign-in off, a private DNS zone, and two Container Apps jobs that set up and test database access.
- Cloudflare DNS records, zone settings and DNSSEC.
- An alert that emails me when 5 or more requests fail within 5 minutes.

## Results

| Check | Result |
| --- | --- |
| Changes | From pull request #1 onwards, every apply ran in the pipeline from a saved plan, after my approval. The DNS, network, app and certificate stages before it were applied from my PC. I made one change by hand on 30th December, rolling back a practice bad release, and reverted the code straight afterwards |
| Azure sign-in | Workload identity federation, no client secret. One identity each for the plan, the push and the apply |
| App | `/` and `/health` work with no database. `/visits` adds a row and shows the count, signed in to PostgreSQL as the app's managed identity |
| Image | Built and scanned on every pull request. Pushed from `main` only, by an identity that can't do anything else |
| App's database access | Insert and select worked. Delete and create table were refused with `permission denied` |
| Database exposure | No public endpoint, Entra sign-in only. The app and both jobs check the server's certificate and name (`verify-full`) |
| TLS | Full (strict), TLS 1.3 minimum, managed certificate on the custom domain |
| Post-quantum | `X25519MLKEM768` between visitors and Cloudflare |
| DNSSEC | DS record published at the `.uk` registry, validated with the `ad` flag |
| Alert | Fired just under 4 minutes after the first failure, in a test and again in the practice incident |
| Rollback | A practice bad release was out for 6 minutes from first error to recovery ([review](docs/incidents/2026-12-30-practice-bad-release.md)) |
| Failed request during a release | Reproduced on purpose, then prevented by keeping one replica awake ([Findings](docs/findings.md)) |

`/visits` before and after the setup job:

![503 before the setup job, then the count rising from 1 to 6](docs/images/visits-counting.png)

Setup job logs:

![Setup job creating the role, table and grants](docs/images/db-setup-logs.png)

Test job logs:

![Test job showing insert working and delete and create table refused](docs/images/db-test-logs.png)

## Usage

Changes go through Azure Pipelines. A pull request builds and scans the image and plans the infrastructure. After the merge, the pipeline pushes the image, plans again and waits for my approval on the `prod` environment before it applies the saved plan.

The pipeline needs three service connections (`sc-secure-app-plan-tf`, `sc-secure-app-push-tf` and `sc-secure-app-tf`), a variable group called `vg-secure-app-tf`, and a Key Vault holding the Cloudflare edit token. `scripts/create-pipeline-access.sh` creates the vault and the plan identity. `scripts/create-release-access.sh` creates the push identity and lets the apply identity grant the app its pull role. The database is off by default. Setting `database_enabled` to `true` creates it, and setting it back to `false` destroys it.

## Configuration

| Variable | Purpose | Default |
| --- | --- | --- |
| `subscription_id` | Azure subscription | none |
| `cloudflare_zone_id` | The Cloudflare zone | none |
| `cname_proxied` | Send traffic through Cloudflare's proxy | `false` |
| `database_enabled` | Create PostgreSQL and the jobs | `false` |
| `my_object_id`, `my_upn` | Me as a PostgreSQL admin | none |
| `alert_email` | Where alerts are sent. Marked sensitive | none |
| `app_image` | The image to run, ending in its digest. Worked out by the pipeline on each run | none |

The Cloudflare token is read from `CLOUDFLARE_API_TOKEN`. The plan uses a read-only token from the variable group. The apply reads one with edit rights from Key Vault.

## Layout

```
app/                   the Python app and its Dockerfile
infra/                 Terraform
azure-pipelines.yml    build, push, plan and apply
scripts/               certificate inventory, a site watcher, and the pipeline's identities and vault
docs/                  detail, runbook, incident reviews, diagrams and screenshots
```

## Known limitations

- The plan identity can read the whole `tfstate` container and the apply identity can write to it. It holds other projects' state too. An ABAC condition would limit both to this project's file.
- The app scales to zero. The first visitor after a quiet spell waits for it to start, and a request that arrives during a release can fail with a 524. One replica kept running would prevent both for about £4.40 a month when idle. I tested that and turned it off again, because nobody depends on this app.
- The alert counts failures that Azure sees. It misses errors made by Cloudflare, such as a 524, and stays quiet if no traffic arrives at all. A check from outside would cover both.
- `/visits` is public and writes a row on every request, bots included.
- The app's own Azure address still answers, which bypasses Cloudflare. Production would limit ingress to Cloudflare.
- The registry can be reached from the internet, though nothing gets in without an Entra token and a role. A private endpoint needs the Premium tier.
- Images are scanned when the pipeline runs. Nothing rescans one that's already deployed.
- The Key Vault, the plan identity and the push identity sit outside Terraform, and nothing would flag a change to them. Importing them is next.
- The plan identity can list container app secrets, because the provider asks for them on every refresh. The app has none today.
- Only the visitor-to-Cloudflare leg is post-quantum. Cloudflare to Azure uses `X25519`.
- The certificate binding is one manual CLI step, because the provider can't set it.
- The Cloudflare tokens expire on 31st March 2027 and are replaced by hand.
- The pipeline scans the image. The Terraform only gets formatting and validity checks, with no linter or security scanner yet.
- I approve my own changes. On a team, someone else would.

## More detail

- [Pipeline](docs/pipeline.md)
- [Database access](docs/database.md)
- [Post-quantum](docs/post-quantum.md)
- [Runbook](docs/runbook.md)
- [Incident review: a 524 during a release](docs/incidents/2026-12-29-524-during-a-release.md)
- [Incident review: practice bad release](docs/incidents/2026-12-30-practice-bad-release.md)
- [Findings](docs/findings.md)
- [Decisions](docs/decisions.md)
