locals {
  app_hostname = "app.ajwportfolio.uk"
}

resource "azurerm_container_app_custom_domain" "app" {
  name             = local.app_hostname
  container_app_id = azurerm_container_app.app.id

  # Azure checks the asuid TXT record when the hostname is added, and nothing here references it, so Terraform has to be told the order.
  depends_on = [
    cloudflare_dns_record.app_asuid,
    cloudflare_dns_record.app_cname,
  ]

  # Azure sets the binding itself once the managed certificate is issued.
  lifecycle {
    ignore_changes = [certificate_binding_type, container_app_environment_certificate_id]
  }
}

# Azure issues this for a hostname already added to an app in the environment, and renews it while the CNAME points straight at the app.
resource "azurerm_container_app_environment_managed_certificate" "app" {
  name                         = "cert-app-tf"
  container_app_environment_id = azurerm_container_app_environment.app.id
  subject_name                 = local.app_hostname
  domain_control_validation    = "CNAME"

  depends_on = [azurerm_container_app_custom_domain.app]
}