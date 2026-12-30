# Findings

Faults I hit while building this, in the order they came up.

## Custom domain validation failed on the first apply

- Symptom: `InvalidCustomHostNameValidation` when adding the custom domain.
- Checks: `dig TXT` showed the `asuid` record, but it had only just been created.
- Cause: Azure checked for the record before it had propagated.
- Fix: ran the apply again once the record resolved.

## Managed certificate created but not bound

- Symptom: the certificate existed, but the hostname had no binding.
- Checks: in azurerm 5.15 the binding is read-only.
- Cause: the provider can't set it.
- Fix: one `az containerapp hostname bind`, with `lifecycle { ignore_changes }` on the attribute so Terraform leaves it alone.

## Zone settings returned 403

- Symptom: Cloudflare error 9109 when applying `zone-settings.tf`.
- Checks: the token only had DNS Edit.
- Cause: zone settings need their own permission.
- Fix: added Zone Settings Edit and nothing broader.

## TTL changed on every plan

- Symptom: each plan wanted to change the CNAME's TTL.
- Checks: Cloudflare showed a TTL of 1 on the record.
- Cause: proxied records always use automatic TTL, which the API reports as 1.
- Fix: `ttl = var.cname_proxied ? 1 : 300`.

## Cloudflare's automatic SSL mode was still on

- Symptom: after apply the dashboard showed Full (strict), but with automatic mode enabled and another scan scheduled.
- Checks: the encryption mode page had Automatic SSL/TLS selected.
- Cause: the encryption mode and automatic mode are separate settings. A later scan could have changed the mode outside Terraform.
- Fix: `ssl_automatic_mode = "custom"`.

## A literal variable name reached Terraform

- Symptom: Terraform received `$(database_enabled)` as a value.
- Checks: the variable wasn't in the variable group.
- Cause: Azure Pipelines leaves an undefined macro as plain text.
- Fix: added the variable to the group.

## PostgreSQL SKU not available

- Symptom: `SkuNotAvailable` for Burstable B1ms.
- Checks: looked up other SKUs and their price with the Azure Retail Prices API.
- Cause: B1ms wasn't offered to my subscription in that region.
- Fix: `GP_Standard_D2ds_v5`, destroyed after each test.

## Jobs drifted after apply

- Symptom: each plan wanted to change both jobs' workload profile.
- Checks: Azure had set `Consumption` on them.
- Cause: in a workload profiles environment, Azure fills in the profile if Terraform doesn't.
- Fix: `workload_profile_name = "Consumption"` on both jobs.

## A request failed with a 524 during a release

- Symptom: straight after an apply that changed the app's settings, one request to `/` returned a 524. Cloudflare had connected and got no answer within its limit. The next request, to `/visits`, answered at once.
- Checks: three more requests to `/` took about 0.13 seconds each. The page doesn't use the database. The system logs (`ContainerAppSystemLogs_CL`) gave the order of events:

| Time | Event |
| --- | --- |
| 13:57:04 | New revision created. The old one, scaled to zero, still had all the traffic |
| 13:57:49 | A replica was scheduled for the old revision |
| 13:58:10 | Traffic moved to the new revision |
| 13:58:11 | Old revisions being deactivated |
| 13:58:31 | The old revision's container started |

- Cause: most likely the request woke the old revision, which was retired before it could answer. The logs show the sequence but not which request started the replica.
- Test: on 30th December I released twice and sent one request 40 seconds after each new revision appeared.

| | `min_replicas = 0` | `min_replicas = 1` |
| --- | --- | --- |
| Result | 524 after 125 seconds | 200 after 0.18 seconds |
| Answered by | Nothing. Azure began starting a replica of the old revision 2 seconds after the request | The old revision |

- Fix: `min_replicas = 1`. I set it back to 0 afterwards, because this app has no visitors to protect. One test each way supports the cause without guaranteeing it.

## No old revisions to roll back to

- Symptom: before a release I listed every revision, and only the current one was there.
- Checks: `maxInactiveRevisions` on the live app was 0. Azure's documentation gives a default of 100.
- Cause: `max_inactive_revisions` wasn't in my Terraform. azurerm 5.15 sends 0 when it's missing.
- Fix: set it to 10. It was needed the same day, when I rolled back by copying an old revision.

## A bad release passed every check

- Symptom: on 30th December the home page returned 500 straight after a release. This was a practice incident with a known fault.
- Checks: the build, both probes and the traffic switch had all passed. The app's log had `KeyError: 'WELCOME_MESSAGE'` 168 times, the same number of failures I counted from outside.
- Cause: the code read a setting that didn't exist in Azure. Every check called `/health`, which doesn't use it.
- Fix: the build now loads `/` as well. With the same fault put back, the new check fails.

## The alert fired when nothing was wrong

- Symptom: ten visits to `/visits` set off the alert.
- Checks: the database was switched off, as intended.
- Cause: a page that was off on purpose returned a 503, which counts as a server error.
- Fix: it returns a 404 when the database is switched off. A database that fails still gives a 503.
