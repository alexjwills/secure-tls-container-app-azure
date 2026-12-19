resource "azurerm_log_analytics_workspace" "app" {
  name                = "log-secure-app-tf"
  location            = local.location
  resource_group_name = azurerm_resource_group.app.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

# The app's own identity, used to sign in to PostgreSQL without a password. The sample image is public and needs no identity to pull.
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

  # Consumption only: no fixed charge, and apps can scale to zero.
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
  workload_profile_name        = "Consumption"
  tags                         = local.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  template {
    min_replicas = 0
    max_replicas = 1

    # Microsoft's sample image, as a placeholder for the app's own image.
    container {
      name   = "app"
      image  = "mcr.microsoft.com/k8se/quickstart:latest"
      cpu    = 0.25
      memory = "0.5Gi"
    }
  }

  ingress {
    external_enabled = true
    target_port      = 80

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }
}

output "app_default_fqdn" {
  value = azurerm_container_app.app.ingress[0].fqdn
}