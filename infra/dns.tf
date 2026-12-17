# Test record in the documentation range (192.0.2.0/24): proves Terraform can manage
# the zone, and the address can never belong to a real server.
resource "cloudflare_dns_record" "test" {
  zone_id = "${var.cloudflare_zone_id}"
  name    = "test.ajwportfolio.uk"
  type    = "A"
  content = "192.0.2.10"
  ttl     = 300
  proxied = false
  comment = "Managed by Terraform"
}