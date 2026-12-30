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
4. Grants the app's role select and insert on `visits`, and use of the sequence that numbers the rows.

## Test job

A second job, running as the app's identity `id-secure-app-tf`:

| Action | Result |
| --- | --- |
| Insert a row | Worked |
| Count rows | `rows in visits: 7` |
| Delete | `permission denied for table visits` |
| Create table | `permission denied for schema public` |

A refusal only counts if PostgreSQL says `permission denied`. My first version passed on any error, including a typo or an expired token.

Both jobs log to Log Analytics. I read the results with KQL on `ContainerAppConsoleLogs_CL`.

## The app

`/visits` signs in as `id-secure-app-tf`, adds a row and returns the count.

- The app asks for a token on every connection. The Azure library reuses the current one until it's close to expiring. A token fetched once at start-up would stop working after an hour or less.
- Terraform sets the `PG...` environment variables only while the database exists. Without them the app returns a 404 on `/visits`, and the other pages carry on. If the database exists and can't be reached, it's a 503.
- No password or token is stored in the image, the settings or the state.

## Checking the server

The app and both jobs connect with `verify-full`. It checks that the certificate was issued by a trusted authority and matches the server's name before the token is sent. `require` only encrypts the connection.

`PGSSLROOTCERT` points at the certificate bundle already in each image. Microsoft's documentation warns that full verification may not be possible with private networking. It works here using the server's own `postgres.database.azure.com` name.

## Cost

Compute was £0.1571 an hour on 29th December 2026, before storage. The server sits behind `database_enabled` (default `false`) and is destroyed after each test. The delegated subnet stays, as it costs nothing.
