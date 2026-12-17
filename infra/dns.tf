# Test record in the documentation range (192.0.2.0/24): proves Terraform can manage
# the zone, and the address can never belong to a real server.
resource "cloudflare_dns_record" "test" {
  zone_id = var.cloudflare_zone_id
  name    = "test.ajwportfolio.uk"
  type    = "A"
  content = "192.0.2.10"
  ttl     = 300
  proxied = false
  comment = "Managed by Terraform"
}

# Browsers follow this to the app. DNS only: the CA has to see the direct CNAME to Azure to issue and renew the certificate.
resource "cloudflare_dns_record" "app_cname" {
  zone_id = var.cloudflare_zone_id
  name    = local.app_hostname
  type    = "CNAME"
  content = "ca-secure-app-tf.purpledune-6218a530.uksouth.azurecontainerapps.io"
  ttl     = 300
  proxied = false
  comment = "Managed by Terraform"
}

# Proves to Azure that I own the domain before it will attach it to my app.
resource "cloudflare_dns_record" "app_asuid" {
  zone_id = var.cloudflare_zone_id
  name    = "asuid.${local.app_hostname}"
  type    = "TXT"
  content = azurerm_container_app.app.custom_domain_verification_id
  ttl     = 300
  proxied = false
  comment = "Managed by Terraform"
}