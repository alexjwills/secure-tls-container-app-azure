# Decisions

| Decision | Why | Trade-off |
| --- | --- | --- |
| A container app, not a job, as the public endpoint | A Container Apps job can't take a custom domain | None for this purpose |
| Cloudflare proxied in front of Azure | Visitors get post-quantum key exchange, which Azure ingress doesn't offer | The Cloudflare to Azure leg is still classical |
| Full (strict) and TLS 1.3 minimum | Cloudflare checks Azure's certificate, and hybrid key exchange needs TLS 1.3 | Very old clients can't connect |
| Workload identity federation for the pipeline | No client secret to store or rotate | Setup takes longer than pasting a secret |
| Apply the saved plan after approval | What I approved is exactly what runs | A plan can go stale if someone else changes things in between |
| Separate identities for plan and apply | A pull request runs its own YAML, and the approval only covers the apply stage. The plan can read and nothing more | Two connections and two sets of roles to look after |
| A branch check on the apply connection | A pull request can't edit it, unlike a condition in the YAML | One more setting outside the repo |
| `-lock=false` on the plan | The plan identity can't write to the state container, and a lock is a write | A plan made during an apply could be out of date |
| Two Cloudflare tokens, with the edit one in Key Vault | A pull request can only reach the read-only one. Reads of the edit token are logged | Both need replacing by hand before they expire |
| Vault and plan identity by script, not Terraform | The pipeline can't create what it signs in with, and the secret's value stays out of state | Terraform won't notice changes to them until they're imported |
| A third identity for pushing images | Whoever can push decides what runs. It can write to one registry, from `main` only | Another connection and identity to look after |
| Push in its own pipeline stage | A connection's checks apply to the whole stage. In the build stage it would block every pull request | The image is passed between stages as a file |
| Push the image that was scanned | The build stage saves the image and the push stage uploads that file, as with the saved plan | A larger artifact on each run |
| Tag by Git's hash of `app/`, deploy by digest | Unchanged app files reuse the existing image, and a digest can't be moved | Tags aren't readable version numbers |
| Repository permissions mode on the registry | Owner and Contributor manage the registry without reaching the images | `AcrPull` and `AcrPush` don't work in this mode. It uses the newer Repository Reader and Writer roles |
| The apply identity can grant one role to one identity | Terraform manages the app's pull role, and the pipeline can't grant itself anything | If the app's identity is rebuilt, the condition needs updating |
| Grype for image scanning, pinned and checksum checked | Chosen over Trivy, which had malicious releases published in March 2026 | A new high-severity finding with a fix can block an unrelated pull request |
| Readiness doesn't check the database | Every replica shares it. They would all fail together and take down pages that don't need it | The alert has to catch a database fault, through the 503s on `/visits` |
| Alert on a count of failures, not a percentage | With little traffic, one failure in three requests looks like a 33% outage | A busy service would alert on how fast its error budget is going |
| Objective of 99.5% of requests succeeding over 30 days | About three and a half hours of failure a month, which is realistic for one person and one replica | Not high enough for a service people rely on |
| Roll back by hand, then revert | Visitors wait for one command, not a whole pipeline run | For a few minutes the cloud is ahead of the code |
| `min_replicas = 0` | Nobody depends on this app | A request during a release can fail. For a real service I'd pay the £4.40 a month and set it to 1 |
| Keep 10 old revisions | A rollback copies one. Inactive revisions aren't billed | None |
| `verify-full`, not `require` | The token is the password. The app checks who the server is before sending it | The image needs the right root certificates |
| Entra-only PostgreSQL with no public access | No passwords to leak and nothing to reach from the internet | Setting up roles needs a job inside the VNet |
| A separate identity for database admin | The app's identity never gets admin rights | One more identity to manage |
| Database behind a switch, off by default | It's the only real cost | Each test means a create and a destroy |
| Providers pinned, no `init -upgrade` | Kept to versions I'd already verified after HashiCorp's December incident | Updates are a deliberate step |
| Certificate binding by CLI with `ignore_changes` | The provider can't set it | One step outside Terraform |
