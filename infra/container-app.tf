resource "azurerm_log_analytics_workspace" "app" {
  name                = "log-secure-app-tf"
  location            = local.location
  resource_group_name = azurerm_resource_group.app.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

# The app's own identity. It pulls the image and signs in to PostgreSQL, with no password for either.
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-secure-app-tf"
  location            = local.location
  resource_group_name = azurerm_resource_group.app.name
  tags                = local.tags
}

resource "azurerm_container_app_environment" "app" {
  name                       = "cae-secure-app-tf"
  location                   = local.location
  resource_group_name        = azurerm_resource_group.app.name
  infrastructure_subnet_id   = azurerm_subnet.aca.id
  logs_destination           = "log-analytics"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.app.id
  tags                       = local.tags

  # Consumption only, so apps can scale to zero.
  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }

  # Deleting an environment took over 30 minutes in abac-azure-container-apps.
  timeouts {
    delete = "60m"
  }
}

resource "azurerm_container_app" "app" {
  name                         = "ca-secure-app-tf"
  container_app_environment_id = azurerm_container_app_environment.app.id
  resource_group_name          = azurerm_resource_group.app.name
  revision_mode                = "Single"
  max_inactive_revisions       = 10 # the provider sends 0 if this is missing, which leaves nothing to roll back to
  workload_profile_name        = "Consumption"
  tags                         = local.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  # Pull with the managed identity, no registry password
  registry {
    server   = azurerm_container_registry.app.login_server
    identity = azurerm_user_assigned_identity.app.id
  }

  template {
    min_replicas = 0 # sleeps when quiet, because nobody depends on it. 1 avoids a failed request during a release: docs/findings.md
    max_replicas = 1

    container {
      name   = "app"
      image  = var.app_image
      cpu    = 0.25
      memory = "0.5Gi"

      # Picks which identity the code signs in as. Grants nothing.
      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.app.client_id
      }

      # Only set while the database exists. Without PGHOST the app answers 404 on /visits.
      dynamic "env" {
        for_each = var.database_enabled ? {
          PGHOST        = azurerm_postgresql_flexible_server.db[0].fqdn
          PGDATABASE    = azurerm_postgresql_flexible_server_database.app[0].name
          PGUSER        = azurerm_user_assigned_identity.app.name
          PGSSLMODE     = "verify-full"
          PGSSLROOTCERT = "/etc/ssl/certs/ca-certificates.crt"
        } : {}
        content {
          name  = env.key
          value = env.value
        }
      }

      # Neither probe checks the database: restarting the app wouldn't fix it, and / still works without it.
      liveness_probe {
        transport               = "HTTP"
        path                    = "/health"
        port                    = 8080
        interval_seconds        = 10
        failure_count_threshold = 3
      }

      readiness_probe {
        transport               = "HTTP"
        path                    = "/health"
        port                    = 8080
        interval_seconds        = 5
        failure_count_threshold = 3
      }
    }
  }

  ingress {
    external_enabled = true
    target_port      = 8080

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  # No reference links the app to its pull role, so make the order explicit
  depends_on = [azurerm_role_assignment.app_acr_pull]
}

output "app_default_fqdn" {
  value = azurerm_container_app.app.ingress[0].fqdn
}
