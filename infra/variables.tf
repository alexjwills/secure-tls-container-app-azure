variable "subscription_id" {
  type = string
}

variable "cloudflare_zone_id" {
  type = string
}

# Off by default: Azure can only issue and renew the managed certificate while the CNAME is DNS only.
variable "cname_proxied" {
  type    = bool
  default = false
}

# Off by default: the PostgreSQL server bills by the hour.
variable "database_enabled" {
  type    = bool
  default = false
}

# My Entra user, made a database administrator. Kept out of the repo, set in the variable group.
variable "my_object_id" {
  type = string
}

variable "my_upn" {
  type = string
}

# The full image reference, ending in its digest. The pipeline works it out, so it isn't in the variable group.
variable "app_image" {
  type = string

  validation {
    condition     = length(var.app_image) > 0 && !startswith(var.app_image, "$(")
    error_message = "app_image is empty or still a pipeline placeholder."
  }
}

# Where alerts go. Set in the variable group, so my address isn't in a public repo.
variable "alert_email" {
  type      = string
  sensitive = true

  validation {
    condition     = strcontains(var.alert_email, "@")
    error_message = "alert_email isn't an email address. Check it's in the variable group."
  }
}