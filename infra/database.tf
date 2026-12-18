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

# Signs in to the server only to run the one-off setup job (stage 2).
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