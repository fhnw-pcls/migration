# AWS Region für Route53
variable "aws_region" {
  description = "AWS Region"
  type        = string
  default     = "eu-central-1"
}

# Name der bestehenden Route53 Hosted Zone
variable "route53_zone_name" {
  description = "Route53 hosted zone"
  type        = string
  default     = "pcls08.cloudlab.fhnw.ch"
}

# Subdomain, die auf Azure zeigen soll (z.B. chatbots.pcls08.cloudlab.fhnw.ch)
variable "subdomain_name" {
  description = "Subdomain (z.B. chatbots)"
  type        = string
  default     = "chatbots"
}

# Zielhostname der Azure App/Function (ohne Protokoll)
# Beispiel: func-connecting-worlds.azurewebsites.net
variable "azure_app_hostname" {
  description = "Azure App/Function Hostname (ohne https://)"
  type        = string

  # Validierung: muss ein Azure Web App Hostname sein
  validation {
    condition     = can(regex("azurewebsites\\.net$", var.azure_app_hostname))
    error_message = "Hostname muss auf .azurewebsites.net enden."
  }
}

# TXT-Wert für Azure Domain Verification (asuid-Token)
variable "azure_verification_value" {
  description = "Azure TXT Verifikationswert (asuid)"
  type        = string
  sensitive   = true  # wird nicht im Output angezeigt
}

# TTL für CNAME Record (kurz für schnelle Propagation)
variable "cname_record_ttl" {
  description = "TTL für CNAME Record"
  type        = number
  default     = 30   # 30 Sekunden
}

# TTL für TXT Record (nach Validierung irrelevant)
variable "txt_record_ttl" {
  description = "TTL für TXT Record"
  type        = number
  default     = 60   # 60 Sekunden
}
