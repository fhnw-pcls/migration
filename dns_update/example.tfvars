# Beispiel terraform.tfvars für verschiedene Szenarios
# Kopiere diese Datei und passe die Werte an

# ============================================
# PRODUCTION - Azure Function App
# ============================================
# aws_region                = "eu-central-1"
# route53_zone_name         = "pcls08.cloudlab.fhnw.ch"
# subdomain_name            = "chatbots"
# azure_function_ip         = "20.208.5.38"
# azure_verification_value  = "549EB7DE26B7BD57C88B93236BF9BA1561D1652B33C22DFDB01D5EDA71DBF110"
# a_record_ttl              = 5
# txt_record_ttl            = 60

# ============================================
# STAGING - Testing mit anderem Subdomain
# ============================================
# aws_region                = "eu-central-1"
# route53_zone_name         = "pcls08.cloudlab.fhnw.ch"
# subdomain_name            = "chatbots-staging"
# azure_function_ip         = "20.208.5.38"
# azure_verification_value  = "STAGING_VERIFICATION_VALUE_HERE"
# a_record_ttl              = 60
# txt_record_ttl            = 60

# ============================================
# DEV - Lokale Testumgebung
# ============================================
# aws_region                = "eu-central-1"
# route53_zone_name         = "pcls08.cloudlab.fhnw.ch"
# subdomain_name            = "chatbots-dev"
# azure_function_ip         = "127.0.0.1"  # Nur zum Testen!
# azure_verification_value  = "DEV_VERIFICATION_VALUE"
# a_record_ttl              = 300
# txt_record_ttl            = 300
