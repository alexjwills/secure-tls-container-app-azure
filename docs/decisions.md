# Decisions

| Decision | Why | Trade-off |
| --- | --- | --- |
| A container app, not a job, as the public endpoint | A Container Apps job can't take a custom domain | None for this purpose |
| Cloudflare proxied in front of Azure | Visitors get post-quantum key exchange, which Azure ingress doesn't offer | The Cloudflare to Azure leg is still classical |
| Full (strict) and TLS 1.3 minimum | Cloudflare checks Azure's certificate, and hybrid key exchange needs TLS 1.3 | Very old clients can't connect |
| Workload identity federation for the pipeline | No client secret to store or rotate | Setup takes longer than pasting a secret |
| Apply the saved plan after approval | What I approved is exactly what runs | A plan can go stale if someone else changes things in between |
| A separate Cloudflare token for the pipeline | Stored only as a secret in the variable group. It can be revoked without touching the token I used on my PC | It needs rotating by hand before it expires |
| Entra-only PostgreSQL with no public access | No passwords to leak and nothing to reach from the internet | Setting up roles needs a job inside the VNet |
| A separate identity for database admin | The app's identity never gets admin rights | One more identity to manage |
| Database behind a switch, off by default | It's the only real cost | Each test means a create and a destroy |
| Providers pinned, no `init -upgrade` | Kept to versions I'd already verified after HashiCorp's December incident | Updates are a deliberate step |
| Certificate binding by CLI with `ignore_changes` | The provider can't set it | One step outside Terraform |
