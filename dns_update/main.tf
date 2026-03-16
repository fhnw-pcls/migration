############################################
# DNS Migration AWS → Azure
############################################

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.16"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

############################################
# Route53 Hosted Zone laden
############################################

data "aws_route53_zone" "pcls08" {
  name = var.route53_zone_name
}

############################################
# 1. TXT Record für Azure Domain Verification
############################################

resource "aws_route53_record" "chatbots_txt" {
  zone_id = data.aws_route53_zone.pcls08.zone_id
  name    = "asuid.${var.subdomain_name}"
  type    = "TXT"
  ttl     = var.txt_record_ttl

  records = [
    var.azure_verification_value
  ]
}

############################################
# 2. CNAME Record für Azure App Service
############################################

resource "aws_route53_record" "chatbots_cname" {
  zone_id         = data.aws_route53_zone.pcls08.zone_id
  name            = var.subdomain_name
  type            = "CNAME"
  ttl             = var.cname_record_ttl
  allow_overwrite = true

  records = [
    var.azure_app_hostname
  ]
}
