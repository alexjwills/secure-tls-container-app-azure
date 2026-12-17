# Oldest TLS version Cloudflare accepts from visitors when the record is proxied.
resource "cloudflare_zone_setting" "min_tls_version" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "min_tls_version"
  value      = "1.3"  # 1.3 only: no downgrade to older versions, and every current browser supports it. Lower to 1.2 if older clients need access.
}

# Full (strict): Cloudflare connects to Azure over HTTPS and checks the certificate is valid and matches the name.
resource "cloudflare_zone_setting" "ssl_mode" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "ssl"
  value      = "strict"
}

# Custom mode: the encryption mode is set in this code only, so Cloudflare's automatic scans can't change it.
resource "cloudflare_zone_setting" "ssl_automatic_mode" {
  zone_id    = var.cloudflare_zone_id
  setting_id = "ssl_automatic_mode"
  value      = "custom"
}