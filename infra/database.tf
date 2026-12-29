data "azurerm_client_config" "current" {}

# Lets the app find the server by name inside the VNet; the name must end in .postgres.database.azure.com.
resource "azurerm_private_dns_zone" "db" {
  count               = var.database_enabled ? 1 : 0
  name                = "secure-app.private.postgres.database.azure.com"
  resource_group_name = azurerm_resource_group.app.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "db" {
  count                = var.database_enabled ? 1 : 0
  name                 = "link-vnet-secure-app"
  private_dns_zone_id  = azurerm_private_dns_zone.db[0].id
  virtual_network_id   = azurerm_virtual_network.app.id
  registration_enabled = false
}

# Private only, Entra sign-in only: no public endpoint and no passwords.
resource "azurerm_postgresql_flexible_server" "db" {
  count                         = var.database_enabled ? 1 : 0
  name                          = "psql-secure-app-ajw-tf"
  resource_group_name           = azurerm_resource_group.app.name
  location                      = local.location
  version                       = "17"
  sku_name                      = "GP_Standard_D2ds_v5" # Burstable sizes are blocked for new servers in UK South (SkuNotAvailable, December 2026); smallest General Purpose size instead
  storage_mb                    = 32768
  backup_retention_days         = 7
  delegated_subnet_id           = azurerm_subnet.db.id
  private_dns_zone_id           = azurerm_private_dns_zone.db[0].id
  public_network_access_enabled = false

  authentication {
    active_directory_auth_enabled = true
    password_auth_enabled         = false
    tenant_id                     = data.azurerm_client_config.current.tenant_id
  }

  tags = local.tags

  # The zone has to be linked to the VNet before the server can use it.
  depends_on = [azurerm_private_dns_zone_virtual_network_link.db]

  # Azure picks an availability zone if none is given; don't treat that as drift.
  lifecycle {
    ignore_changes = [zone]
  }
}

resource "azurerm_postgresql_flexible_server_database" "app" {
  count     = var.database_enabled ? 1 : 0
  name      = "appdb"
  server_id = azurerm_postgresql_flexible_server.db[0].id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# Signs in to the server only to run the one-off setup job.
resource "azurerm_user_assigned_identity" "db_admin" {
  count               = var.database_enabled ? 1 : 0
  name                = "id-db-admin-tf"
  resource_group_name = azurerm_resource_group.app.name
  location            = local.location
  tags                = local.tags
}

resource "azurerm_postgresql_flexible_server_active_directory_administrator" "me" {
  count               = var.database_enabled ? 1 : 0
  server_name         = azurerm_postgresql_flexible_server.db[0].name
  resource_group_name = azurerm_resource_group.app.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  object_id           = var.my_object_id
  principal_name      = var.my_upn
  principal_type      = "User"
}

resource "azurerm_postgresql_flexible_server_active_directory_administrator" "db_admin" {
  count               = var.database_enabled ? 1 : 0
  server_name         = azurerm_postgresql_flexible_server.db[0].name
  resource_group_name = azurerm_resource_group.app.name
  tenant_id           = data.azurerm_client_config.current.tenant_id
  object_id           = azurerm_user_assigned_identity.db_admin[0].principal_id
  principal_name      = azurerm_user_assigned_identity.db_admin[0].name
  principal_type      = "ServicePrincipal"
}

# One-off setup inside the VNet, as the admin identity: creates the app's role and table. Terraform can't do this, as roles live in the database, not in Azure Resource Manager.
resource "azurerm_container_app_job" "db_setup" {
  count                        = var.database_enabled ? 1 : 0
  name                         = "job-db-setup-tf"
  location                     = local.location
  resource_group_name          = azurerm_resource_group.app.name
  container_app_environment_id = azurerm_container_app_environment.app.id
  workload_profile_name        = "Consumption"
  replica_timeout_in_seconds   = 300
  replica_retry_limit          = 0
  tags                         = local.tags

  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.db_admin[0].id]
  }

  template {
    container {
      name    = "psql"
      image   = local.psql_image
      cpu     = 0.25
      memory  = "0.5Gi"
      command = ["/bin/sh", "-c"]
      args    = [local.db_setup_script]

      env {
        name  = "PGHOST"
        value = azurerm_postgresql_flexible_server.db[0].fqdn
      }
      env {
        name  = "PGUSER"
        value = azurerm_user_assigned_identity.db_admin[0].name
      }
      env {
        name  = "CLIENT_ID"
        value = azurerm_user_assigned_identity.db_admin[0].client_id
      }
      env {
        name  = "PGSSLMODE"
        value = "verify-full"
      }
      env {
        name  = "PGSSLROOTCERT"
        value = "/etc/ssl/certs/ca-certificates.crt"
      }
    }
  }

  # The identity must be a database administrator before the job can sign in.
  depends_on = [azurerm_postgresql_flexible_server_active_directory_administrator.db_admin]
}

locals {
  # Only used for psql. Pinned by digest: this is 17-alpine on 29th December 2026.
  psql_image = "docker.io/library/postgres@sha256:84962f84a57fd2e6333de040999ad81cb6497e10bbf428579955fec06c5db325"

  # Gets a PostgreSQL token from the job's managed identity and uses it as the password; nothing is stored.
  db_setup_script = <<-EOT
    set -eu
    TOKEN=$(wget -qO- --header "X-IDENTITY-HEADER: $IDENTITY_HEADER" \
      "$IDENTITY_ENDPOINT?resource=https://ossrdbms-aad.database.windows.net&api-version=2019-08-01&client_id=$CLIENT_ID" \
      | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')
    export PGPASSWORD="$TOKEN"

    psql -d postgres -tAc "select 1 from pg_roles where rolname = 'id-secure-app-tf'" | grep -q 1 \
      || psql -d postgres -v ON_ERROR_STOP=1 -c "select * from pgaadauth_create_principal('id-secure-app-tf', false, false);"

    psql -d appdb -v ON_ERROR_STOP=1 <<'SQL'
    CREATE TABLE IF NOT EXISTS visits (
      id         bigserial PRIMARY KEY,
      visited_at timestamptz NOT NULL DEFAULT now(),
      host       text
    );
    GRANT CONNECT ON DATABASE appdb TO "id-secure-app-tf";
    GRANT USAGE ON SCHEMA public TO "id-secure-app-tf";
    GRANT SELECT, INSERT ON visits TO "id-secure-app-tf";
    GRANT USAGE ON SEQUENCE visits_id_seq TO "id-secure-app-tf";
    SQL
    echo "setup complete"
  EOT
}

# Proves the app's identity can add and read visits, and is refused anything else.
resource "azurerm_container_app_job" "db_test" {
  count                        = var.database_enabled ? 1 : 0
  name                         = "job-db-test-tf"
  location                     = local.location
  resource_group_name          = azurerm_resource_group.app.name
  container_app_environment_id = azurerm_container_app_environment.app.id
  workload_profile_name        = "Consumption"
  replica_timeout_in_seconds   = 300
  replica_retry_limit          = 0
  tags                         = local.tags

  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  template {
    container {
      name    = "psql"
      image   = local.psql_image
      cpu     = 0.25
      memory  = "0.5Gi"
      command = ["/bin/sh", "-c"]
      args    = [local.db_test_script]

      env {
        name  = "PGHOST"
        value = azurerm_postgresql_flexible_server.db[0].fqdn
      }
      env {
        name  = "PGUSER"
        value = azurerm_user_assigned_identity.app.name
      }
      env {
        name  = "CLIENT_ID"
        value = azurerm_user_assigned_identity.app.client_id
      }
      env {
        name  = "PGSSLMODE"
        value = "verify-full"
      }
      env {
        name  = "PGSSLROOTCERT"
        value = "/etc/ssl/certs/ca-certificates.crt"
      }
    }
  }

  depends_on = [azurerm_container_app_job.db_setup]
}

locals {
  # Signs in as the app's identity. Each refusal has to come from PostgreSQL, or the test fails.
  db_test_script = <<-EOT
    set -eu
    TOKEN=$(wget -qO- --header "X-IDENTITY-HEADER: $IDENTITY_HEADER" \
      "$IDENTITY_ENDPOINT?resource=https://ossrdbms-aad.database.windows.net&api-version=2019-08-01&client_id=$CLIENT_ID" \
      | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')
    export PGPASSWORD="$TOKEN"

    # Passes only when PostgreSQL itself says permission denied. A typo, a lost connection or an expired token fails the test.
    must_be_refused() {
      if OUT=$(psql -d appdb -v ON_ERROR_STOP=1 -c "$2" 2>&1); then
        echo "UNEXPECTED: $1 was allowed"; exit 1
      fi
      echo "$OUT"
      case "$OUT" in
        *"permission denied"*) echo "$1 refused, as expected" ;;
        *) echo "UNEXPECTED: $1 failed for another reason"; exit 1 ;;
      esac
    }

    psql -d appdb -v ON_ERROR_STOP=1 -c "INSERT INTO visits (host) VALUES ('job-db-test');"
    echo "rows in visits: $(psql -d appdb -tAc 'SELECT count(*) FROM visits;')"
    must_be_refused "delete" "DELETE FROM visits;"
    must_be_refused "create table" "CREATE TABLE not_allowed (id int);"
    echo "test complete"
  EOT
}