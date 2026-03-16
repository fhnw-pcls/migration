#!/bin/bash
set -e   # Script stoppt sofort, wenn ein Fehler auftritt

echo "================================================"
echo "Update Route53 DNS to Azure (Terraform)"
echo "================================================"

##
## Farben für Ausgabe
##
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

##
## AWS Profil setzen (für Terraform & AWS CLI)
## Dieses Profil muss vorher via SSO eingeloggt werden:
##    aws sso login --profile contributor-p-028474150705
##
export AWS_PROFILE=contributor-p-028474150705

##
## Prüfen, ob Terraform installiert ist
##
if ! command -v terraform &> /dev/null; then
    echo -e "${RED}Fehler: Terraform ist nicht installiert!${NC}"
    exit 1
fi

##
## AWS Credentials prüfen
## Wenn token abgelaufen - Hinweis zum erneuten SSO Login
##
echo -e "${BLUE}Verifiziere AWS Credentials...${NC}"
if ! aws sts get-caller-identity --query "Account" --output text &> /dev/null; then
    echo -e "${RED}Fehler: AWS Authentifizierung fehlgeschlagen!${NC}"
    echo "Führe aus: aws sso login --profile contributor-p-028474150705"
    exit 1
fi
echo -e "${GREEN} AWS authentifiziert${NC}"

echo ""
echo -e "${YELLOW}DNS Migration: AWS Load Balancer - Azure Function App${NC}"
echo ""

##
## Benutzer-Info: Übersicht der DNS-Änderung
##
echo "Diese Änderung:"
echo "   Entfernt: AWS Load Balancer (pcls-app-lb-755440445.eu-central-1.elb.amazonaws.com)"
echo "   Ziel: Azure Function App:"
echo "       func-connecting-worlds-kb647lryzttcy.azurewebsites.net"
echo ""
echo "Route53 Record wird aktualisiert:"
echo "  Zone: pcls.fhnw.ch"
echo "  Name: chatbots"
echo "  Typ: CNAME"
echo "  Neuer Wert: func-connecting-worlds-kb647lryzttcy.azurewebsites.net"
echo "  TTL: 300 Sekunden"
echo ""

##
## Benutzer muss DNS-Update explizit bestätigen
##
echo -e "${YELLOW}Möchten Sie die DNS-Änderung durchführen? (yes/no)${NC}"
read -r CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo -e "${RED}DNS-Änderung abgebrochen.${NC}"
    exit 1
fi

##
## Schritt 1: Terraform initialisieren
##
echo ""
echo -e "${BLUE}[1/3] Initialisiere Terraform...${NC}"
cd dns_update
terraform init

##
## Schritt 2: Terraform Plan generieren
## target = nur den DNS-Record chatbots_azure ändern
##
echo ""
echo -e "${BLUE}[2/3] Erstelle Terraform Plan...${NC}"
terraform plan \
    -target=aws_route53_record.chatbots_azure \
    -out=dns_change.tfplan

##
## Schritt 3: Terraform Plan anwenden
##
echo ""
echo -e "${BLUE}[3/3] Wende DNS-Änderung an...${NC}"
terraform apply dns_change.tfplan

##
## Abschlussinformationen
##
echo ""
echo -e "${GREEN}================================================${NC}"
echo -e "${GREEN}DNS Update abgeschlossen!${NC}"
echo -e "${GREEN}================================================${NC}"
echo ""

##
## Terraform Output anzeigen (CNAME-FQDN & TTL)
##
echo "DNS Konfiguration:"
terraform output dns_record

echo ""
echo -e "${YELLOW}Wichtig:${NC}"
echo "  • Die DNS Änderung ist in Route53 sofort sichtbar"
echo "  • Globale DNS-Propagation: 1–2 Minuten"
echo "  • Testbefehle:"
echo "        nslookup chatbots.pcls.fhnw.ch"
echo "        dig +short chatbots.pcls.fhnw.ch"
echo "        curl https://chatbots.pcls.fhnw.ch/api/admin/status"
echo ""
echo -e "${GREEN} DNS erfolgreich auf Azure umgestellt!${NC}"
