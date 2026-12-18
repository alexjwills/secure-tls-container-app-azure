resource "cloudflare_dns_record" "test" {
  zone_id = var.cloudflare_zone_id
  name    = "test.ajwportfolio.uk"
  type    = "A"
  content = "192.0.2.10"
  ttl     = 300
  proxied = false
  comment = "Managed by Terraform"
}

# Browsers follow this to the app. DNS only by default so Azure can issue and renew the certificate; proxied when cname_proxied is on, for post-quantum key exchange to visitors.
resource "cloudflare_dns_record" "app_cname" {
  zone_id = var.cloudflare_zone_id
  name    = local.app_hostname
  type    = "CNAME"
  content = azurerm_container_app.app.ingress[0].fqdn
  ttl     = var.cname_proxied ? 1 : 300 # proxied records always use Cloudflare's automatic TTL (1)
  proxied = var.cname_proxied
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

# Signs every record in the zone, so resolvers can check answers came from my zone and weren't forged on the way.
resource "cloudflare_zone_dnssec" "zone" {
  zone_id = var.cloudflare_zone_id
  status  = "active"
}

# The record .uk must publish: a fingerprint of the zone's key, linking the chain of trust from the root down to this zone.
output "dnssec_ds" {
  value = cloudflare_zone_dnssec.zone.ds
}