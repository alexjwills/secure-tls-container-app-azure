# Private registry for the app's image. Sign-in is through Entra only.
resource "azurerm_container_registry" "app" {
  name                 = "crsecureappajwtf"
  resource_group_name  = azurerm_resource_group.app.name
  location             = local.location
  sku                  = "Basic"
  role_assignment_mode = "AbacRepositoryPermissions" # being Contributor doesn't give access to the images
  admin_enabled        = false
  tags                 = local.tags
}

# The apply identity can grant this one role to this one identity only.
resource "azurerm_role_assignment" "app_acr_pull" {
  scope                = azurerm_container_registry.app.id
  role_definition_name = "Container Registry Repository Reader"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
  principal_type       = "ServicePrincipal"
}