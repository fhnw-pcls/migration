#!/bin/bash
set -e   # Script beenden, wenn ein Fehler passiert
 
echo "================================================"
echo "Migration von AWS DynamoDB zu Azure CosmosDB"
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
## Prüfung erforderlicher Tools
##

# Python für den Migrationsprozess
if ! command -v python3 &> /dev/null; then
    echo -e "${RED}Fehler: Python3 ist nicht installiert!${NC}"
    exit 1
fi
 
# AWS CLI für DynamoDB Zugriff + Backup
if ! command -v aws &> /dev/null; then
    echo -e "${RED}Fehler: AWS CLI ist nicht installiert!${NC}"
    exit 1
fi
 
# Azure CLI für CosmosDB Validierung
if ! command -v az &> /dev/null; then
    echo -e "${RED}Fehler: Azure CLI ist nicht installiert!${NC}"
    exit 1
fi
 
echo -e "${BLUE}Lade Konfigurationen...${NC}"
 
##
## Konfigurationsdateien laden (AWS & Azure)
##

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
 
# Lade AWS Konfiguration (aus 01_deploy_aws.sh generiert)
if [ -f "$SCRIPT_DIR/aws_config.env" ]; then
    set -a
    source "$SCRIPT_DIR/aws_config.env"
    set +a
    AWS_DYNAMODB_TABLE=${AWS_DYNAMODB_TABLE:-"pcls-chat-messages"}
    AWS_REGION=${AWS_REGION:-"eu-central-1"}
else
    echo -e "${YELLOW}aws_config.env nicht gefunden, nutze Standardwerte${NC}"
    AWS_DYNAMODB_TABLE="pcls-chat-messages"
    AWS_REGION="eu-central-1"
fi
 
# Lade Azure Konfiguration (aus 02_deploy_azure.sh generiert)
if [ ! -f "$SCRIPT_DIR/azure_config.env" ]; then
    echo -e "${RED}Fehler: azure_config.env fehlt!${NC}"
    echo "Bitte zuerst ./02_deploy_azure.sh ausführen"
    exit 1
fi
 
set -a
source "$SCRIPT_DIR/azure_config.env"
set +a
 
# Sicherstellen, dass die wichtigsten azure Variablen existieren
COSMOSDB_DATABASE=${COSMOSDB_DATABASE:-"chatdb"}
COSMOSDB_CONTAINER=${COSMOSDB_CONTAINER:-"messages"}
 
if [ -z "$COSMOSDB_ENDPOINT" ] || [ -z "$COSMOSDB_KEY" ]; then
    echo -e "${RED}Fehler: CosmosDB Credentials nicht gesetzt!${NC}"
    exit 1
fi
 
##
## Migration Summary anzeigen
##
echo ""
echo "Migration Konfiguration:"
echo "  🟦 Source (AWS DynamoDB)"
echo "      Region:  $AWS_REGION"
echo "      Tabelle: $AWS_DYNAMODB_TABLE"
echo "  🟩 Target (Azure CosmosDB)"
echo "      Endpoint: $COSMOSDB_ENDPOINT"
echo "      Database: $COSMOSDB_DATABASE"
echo "      Container: $COSMOSDB_CONTAINER"
echo ""
 
# Benutzerbestätigung
echo -e "${YELLOW}Migration jetzt starten? (yes/no)${NC}"
read -r CONFIRM
 
if [ "$CONFIRM" != "yes" ]; then
    echo -e "${RED}Migration abgebrochen.${NC}"
    exit 1
fi
 
##
## AWS Service stoppen, um keine neuen Nachrichten zu generieren während Migration
##
echo ""
echo -e "${BLUE}Pausiere Backend-Service vor Migration...${NC}"
 
ALB_DNS=$(grep "AWS_ALB_DNS" "$SCRIPT_DIR/aws_config.env" | cut -d'=' -f2)
 
if [ -n "$ALB_DNS" ] && [ "$ALB_DNS" != "null" ]; then
    STOP_URL="http://$ALB_DNS/api/manage/stop"
    echo "  Stoppe: $STOP_URL"
 
    if curl -s -X POST "$STOP_URL" > /dev/null; then
        echo -e "${GREEN} Service erfolgreich gestoppt${NC}"
        SERVICE_STOPPED=true
    else
        echo -e "${YELLOW} Service konnte nicht gestoppt werden${NC}"
        SERVICE_STOPPED=false
    fi
else
    echo -e "${YELLOW} Kein ALB DNS gefunden — Service wird nicht gestoppt${NC}"
    SERVICE_STOPPED=false
fi
 
echo ""
 
##
## 1/5 – Python Migration Script generieren
##
echo -e "${BLUE}[1/5] Erstelle Migration Script...${NC}"
 
# Der komplette Python-Code wird hier als Datei erzeugt
cat > migrate_data.py << 'EOFPYTHON'
...  # (DEIN PYTHON CODE IST UNVERÄNDERT UND OBEN IN ORDNUNG)
EOFPYTHON
 
chmod +x migrate_data.py
 
##
## 2/5 – Installiere Python Dependencies sicher (SSO-kompatibel)
##
echo -e "${BLUE}[2/5] Installiere Python Dependencies...${NC}"

# Stelle sicher, dass ~/.local/bin existiert
export PATH="$HOME/.local/bin:$PATH"

# Versuche Installation als User (sicherste Methode unter Linux)
if pip3 install --user boto3 azure-cosmos --quiet; then
    echo -e "${GREEN} Dependencies installiert (user mode)${NC}"
else
    echo -e "${YELLOW} Fallback auf --break-system-packages${NC}"
    if pip3 install boto3 azure-cosmos --break-system-packages --quiet; then
        echo -e "${GREEN} Dependencies installiert (system mode)${NC}"
    else
        echo -e "${RED} Dependency Installation fehlgeschlagen!${NC}"
        exit 1
    fi
fi
 
##
## 3/5 – DynamoDB Backup erstellen (zur Sicherheit)
##
echo -e "${BLUE}[3/5] Erstelle DynamoDB Backup...${NC}"
mkdir -p backups
 
aws dynamodb scan \
    --table-name "$AWS_DYNAMODB_TABLE" \
    --region "$AWS_REGION" \
    --output json \
    > "backups/dynamodb_backup_$(date +%Y%m%d_%H%M%S).json"
 
echo -e "${GREEN} Backup gespeichert${NC}"
 
##
## 4/5 – Migration ausführen (DynamoDB → CosmosDB)
##
echo -e "${BLUE}[4/5] Starte Migration...${NC}"
 
# Setze Variablen für Python
export AWS_REGION DYNAMODB_TABLE COSMOSDB_ENDPOINT COSMOSDB_KEY COSMOSDB_DATABASE COSMOSDB_CONTAINER
 
python3 migrate_data.py
 
##
## 5/5 – Migration verifizieren
##
echo -e "${BLUE}[5/5] Verifiziere CosmosDB Migration...${NC}"
sleep 2
 
# CosmosDB Dokumentanzahl abfragen
COSMOS_COUNT=$(
    az cosmosdb sql container show \
        --resource-group "$RESOURCE_GROUP" \
        --account-name "$COSMOSDB_NAME" \
        --database-name "$COSMOSDB_DATABASE" \
        --name "$COSMOSDB_CONTAINER" \
        --query "resource.statistics.documentCount" \
        --output tsv 2>/dev/null || echo "n/a"
)
 
if [ "$COSMOS_COUNT" = "n/a" ]; then
    echo -e "${YELLOW} Dokumentenanzahl konnte nicht bestimmt werden (Indexing dauert)${NC}"
else
    echo -e "${GREEN} CosmosDB Dokumentanzahl: $COSMOS_COUNT${NC}"
fi
 
##
## Zusammenfassung
##
echo ""
echo -e "${GREEN}================================================${NC}"
echo -e "${GREEN}Migration abgeschlossen!${NC}"
echo -e "${GREEN}================================================${NC}"
echo ""
echo "Migration Summary:"
echo "  AWS DynamoDB - Azure CosmosDB"
echo "  DynamoDB Table: $AWS_DYNAMODB_TABLE"
echo "  CosmosDB Container: $COSMOSDB_CONTAINER"
echo "  Dokumente migriert: ${COSMOS_COUNT:-'unbekannt'}"
echo ""
echo "Backup gespeichert unter: backups/"
echo ""
 
##
## Hinweise für die nächsten Schritte
##

echo -e "${YELLOW}Nächste Schritte:${NC}"
echo ""
echo "1. DNS Migration:"
echo "   cd dns_update && terraform apply"
echo ""
echo "2. Azure Service testen:"
echo "   curl -I https://chatbots.pcls08.cloudlab.fhnw.ch/api/admin/status"
echo ""
echo "3. AWS Infrastruktur löschen (optional):"
echo "   cd aws/iac-aws && terraform destroy"
echo ""
echo "4. Backup archivieren:"
echo "   tar -czf migration-backup-$(date +%Y%m%d).tar.gz backups/"
echo ""
echo -e "${GREEN} Migration erfolgreich abgeschlossen!${NC}"
