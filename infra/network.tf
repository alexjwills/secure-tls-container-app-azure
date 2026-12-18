locals {
  location = "uksouth"
  tags = {
    project    = "secure-tls-app"
    managed_by = "terraform"
  }
}

resource "azurerm_resource_group" "app" {
  name     = "rg-secure-app-tf"
  location = local.location
  tags     = local.tags
}

# 10.20.0.0/16 doesn't overlap the networking project (10.0 to 10.2) or the AWS VPC (10.10).
resource "azurerm_virtual_network" "app" {
  name                = "vnet-secure-app-tf"
  location            = local.location
  resource_group_name = azurerm_resource_group.app.name
  address_space       = ["10.20.0.0/16"]
  tags                = local.tags
}

# Delegated to Container Apps: only the environment's own infrastructure can use it.
resource "azurerm_subnet" "aca" {
  name                 = "snet-container-apps"
  resource_group_name  = azurerm_resource_group.app.name
  virtual_network_name = azurerm_virtual_network.app.name
  address_prefixes     = ["10.20.1.0/24"]

  delegation {
    name = "container-apps"
    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

# Delegated to PostgreSQL Flexible Server, which needs a subnet of its own.
resource "azurerm_subnet" "db" {
  name                 = "snet-postgres"
  resource_group_name  = azurerm_resource_group.app.name
  virtual_network_name = azurerm_virtual_network.app.name
  address_prefixes     = ["10.20.2.0/24"]

  delegation {
    name = "postgres"
    service_delegation {
      name    = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}