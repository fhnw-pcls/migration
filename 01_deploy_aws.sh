#!/bin/bash
set -e  # Script sofort beenden, wenn ein Fehler auftritt

echo "================================================"
echo "AWS Infrastructure Deployment"
echo "================================================"

##
## Farben für konsolenausgabe
##
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'  

##
## AWS SSO Profil explizit setzen
## Dieses Profil muss vorher mit "aws sso login --profile contributor-p-028474150705"
## authentifiziert werden.
##
export AWS_PROFILE=contributor-p-028474150705

##
## Prüfen, ob AWS CLI verfügbar ist
##
if ! command -v aws &> /dev/null; then
    echo -e "${RED}Fehler: AWS CLI ist nicht installiert!${NC}"
    exit 1
fi

##
## Prüfen, ob Terraform installiert ist
##
if ! command -v terraform &> /dev/null; then
    echo -e "${RED}Fehler: Terraform ist nicht installiert!${NC}"
    exit 1
fi

##
## Überprüfen der AWS Credentials
## Aufruf: aws sts get-caller-identity
## → Schlägt fehl, wenn:
##    - SSO nicht eingeloggt ist
##    - EXPIRED Token vorliegt
##
echo -e "${BLUE}Verifiziere AWS Credentials...${NC}"
if ! aws sts get-caller-identity --query "Account" --output text &> /dev/null; then
    echo -e "${RED}Fehler: AWS Authentifizierung fehlgeschlagen!${NC}"
    echo "Tipp: aws sso login --profile contributor-p-028474150705"
    exit 1
fi
echo -e "${GREEN}✓ AWS authentifiziert${NC}"

##
## In das Terraform-Infrastrukturverzeichnis wechseln
##
cd ../iac-aws

echo ""
echo -e "${BLUE}[1/5] Initialisiere Terraform...${NC}"
terraform init

##
## Syntax- und Strukturprüfung der Terraform-Konfiguration
##
echo -e "${BLUE}[2/5] Validiere Terraform Konfiguration...${NC}"
terraform validate

##
## Terraform-Plan erzeugen
## - Der Plan zeigt alle Änderungen an AWS-Ressourcen
## - Speichern in iac.tfplan, um deterministisch deployen zu können
##
echo -e "${BLUE}[3/5] Erstelle Terraform Plan...${NC}"
terraform plan -out=iac.tfplan

echo ""
echo -e "${YELLOW}[4/5] Warte auf Bestätigung...${NC}"
echo "Möchten Sie die AWS Infrastruktur deployen? (yes/no)"
read -r CONFIRM

##
## Deployment starten, wenn Benutzer "yes" eingibt
##
if [ "$CONFIRM" = "yes" ]; then
    echo -e "${BLUE}[5/5] Deploy AWS Infrastructure...${NC}"
    terraform apply iac.tfplan
    
    echo -e "${GREEN}✓ AWS Infrastructure erfolgreich deployed!${NC}"
    echo ""
    
    ##
    ## Zeige Terraform-Outputs (wichtige Werte wie ALB-DNS, DynamoDB-Tabelle, etc.)
    ##
    echo "Wichtige Outputs:"
    terraform output
    
    ##
    ## Outputs als JSON speichern
    ##
    echo -e "${BLUE}Speichere AWS Konfiguration...${NC}"
    terraform output -json > ../aws_outputs.json
    
    ##
    ## DynamoDB Tabelle extrahieren
    ## - Falls Fehler, Standardwert verwenden
    ##
    DYNAMODB_TABLE=$(jq -r '.dynamodb_table_name.value' ../aws_outputs.json 2>/dev/null || echo "pcls-chat-messages")
    echo "DynamoDB Table: $DYNAMODB_TABLE"
    
    ##
    ## ALB DNS extrahieren (Load Balancer Endpoint)
    ##
    ALB_DNS=$(jq -r '.load_balancer_dns.value' ../aws_outputs.json 2>/dev/null || echo "")
    if [ -n "$ALB_DNS" ] && [ "$ALB_DNS" != "null" ]; then
        echo "Application URL: http://$ALB_DNS"
        echo "$ALB_DNS" > alb_dns.txt
    else
        echo -e "${YELLOW}⚠ ALB DNS konnte nicht extrahiert werden${NC}"
    fi
    
    ##
    ## Region extrahieren (falls vorhanden)
    ##
    AWS_REGION=$(jq -r '.provider.aws[0].region' ../aws_outputs.json 2>/dev/null || echo "eu-central-1")

    ##
    ## Speichere alle relevanten AWS Werte für spätere Scripte
    ## - azure migration
    ## - datenmigration
    ## - dns update
    ##
    cat > ../aws_config.env << EOF
export AWS_PROFILE=contributor-p-028474150705
export AWS_REGION=$AWS_REGION
export AWS_DYNAMODB_TABLE=$DYNAMODB_TABLE
export AWS_ALB_DNS=$ALB_DNS
EOF
    echo -e "${GREEN}✓ Konfiguration in aws_config.env gespeichert${NC}"
    
else
    ##
    ## Benutzer hat nicht "yes" gesagt -> Abbruch
    ##
    echo -e "${RED}Deployment abgebrochen.${NC}"
    exit 1
fi

##
## Zurück in Hauptverzeichnis
##
cd ../..

echo -e "${GREEN}================================================${NC}"
echo -e "${GREEN}AWS Deployment abgeschlossen!${NC}"
echo -e "${GREEN}================================================${NC}"
echo ""
echo "Nächste Schritte:"
echo ""
echo "1. Warten bis ECS Tasks laufen (2–5 Minuten):"
echo "   aws ecs list-tasks --cluster iac-fargate-cluster --profile contributor-p-028474150705"
echo ""

##
## Anwendung testen, sobald ALB DNS vorhanden ist
##
if [ -n "$ALB_DNS" ] && [ "$ALB_DNS" != "null" ]; then
    echo "2. Teste die Anwendung:"
    echo "   curl http://$ALB_DNS/api/status"
    echo ""
fi

echo "3. Nächster Schritt: Migration zu Azure"
echo "   ./02_deploy_azure.sh"
echo ""
echo -e "${YELLOW}Hinweis: aws_config.env speichert alle AWS-Werte für spätere Migrationsschritte.${NC}"
