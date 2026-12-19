# Database access

## Server

- PostgreSQL flexible server, `GP_Standard_D2ds_v5`, in a subnet delegated to `Microsoft.DBforPostgreSQL/flexibleServers`.
- Public network access off. Password sign-in off. Entra ID sign-in only.
- Name resolution through the private DNS zone `secure-app.private.postgres.database.azure.com`, linked to the VNet.
- Two Entra admins: me, and `id-db-admin-tf`, a managed identity used only by the setup job.

## Setup job

A Container Apps job that runs once, as `id-db-admin-tf`:

1. Gets a token for PostgreSQL from the managed identity endpoint and uses it as the password.
2. Creates a database role for the app's identity with `pgaadauth_create_principal`.
3. Creates the `visits` table.
4. Grants the app's role select and insert only.

## Test job

A second job, running as the app's identity `id-secure-app-tf`:

| Action | Result |
| --- | --- |
| Insert a row | Worked |
| Count rows | `rows in visits: 1` |
| Delete | `permission denied for table visits` |
| Create table | `permission denied for schema public` |

Both jobs log to Log Analytics. I read the results with KQL on `ContainerAppConsoleLogs_CL`.

## Cost

The server costs about $0.21 an hour, so it sits behind `database_enabled` (default `false`). I created it, ran both jobs and destroyed it. The delegated subnet stays, as it costs nothing.
