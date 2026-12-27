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
| Entra-only PostgreSQL with no public access | No passwords to leak and nothing to reach from the internet | Setting up roles needs a job inside the VNet |
| A separate identity for database admin | The app's identity never gets admin rights | One more identity to manage |
| Database behind a switch, off by default | It's the only real cost | Each test means a create and a destroy |
| Providers pinned, no `init -upgrade` | Kept to versions I'd already verified after HashiCorp's December incident | Updates are a deliberate step |
| Certificate binding by CLI with `ignore_changes` | The provider can't set it | One step outside Terraform |
