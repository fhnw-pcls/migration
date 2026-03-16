# DNS Records (TXT + CNAME) als Output
output "dns_records" {
  description = "Alle erzeugten DNS Records"
  value = {
    txt_record = {
      fqdn  = aws_route53_record.chatbots_txt.fqdn     # vollständiger TXT-Record-Name
      value = aws_route53_record.chatbots_txt.records  # TXT-Inhalt (asuid-Token)
      ttl   = aws_route53_record.chatbots_txt.ttl      # TTL für TXT
    }
    cname_record = {
      fqdn  = aws_route53_record.chatbots_cname.fqdn   # vollständiger CNAME-Record-Name
      value = aws_route53_record.chatbots_cname.records # CNAME Ziel (Azure App Service)
      ttl   = aws_route53_record.chatbots_cname.ttl     # TTL für CNAME
    }
  }
  sensitive = true  # versteckt Inhalte beim Terraform-Output
}

# Anleitung für Azure Custom Domain Setup
output "instructions" {
  description = "Weitere Schritte"
  value = [
    "1. Azure Portal → App Service → Custom domains → Add domain",                      # Ort der Domain-Verknüpfung
    "2. Domain eingeben: ${var.subdomain_name}.${var.route53_zone_name}",              # Domain die zu validieren ist
    "3. Azure prüft TXT Record: asuid.${var.subdomain_name}",                          # Azure überprüft den TXT-Record
    "4. Sobald Azure akzeptiert hat → Domain funktioniert",                            # Domain ist aktiv nach Validierung
    "5. Danach kann TTL von CNAME erhöht werden"                                       # TTL optional erhöhen
  ]
}
