#!/bin/bash
set -e   # Stoppt das Script sofort, wenn ein Fehler auftritt

echo "================================================"
echo "Azure Infrastructure Deployment"
echo "================================================"

##
## Farben für farbige Konsolenausgabe
##
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' 

##
## Prüfe, ob Azure CLI installiert ist
##
if ! command -v az &> /dev/null; then
    echo -e "${RED}Fehler: Azure CLI ist nicht installiert!${NC}"
    exit 1
fi

##
## Prüfe, ob jq installiert ist (für JSON-Verarbeitung)
##
if ! command -v jq &> /dev/null; then
    echo -e "${RED}Fehler: jq ist nicht installiert!${NC}"
    exit 1
fi

##
## Wechsel in das Azure Infrastructure-as-Code Verzeichnis
##
cd ../azure/azure-iac

echo -e "${BLUE}[1/6] Login zu Azure...${NC}"
az login   # Interaktives Login

echo -e "${BLUE}[2/6] Zeige aktuelle Subscription...${NC}"
CURRENT_SUB=$(az account show --query "id" --output tsv)

echo "Aktuelle Subscription: $CURRENT_SUB"
echo "Ist dies die richtige Subscription? (yes/no)"
read -r CONFIRM

##
## Falls der Benutzer nicht in der richtigen Subscription ist - Auswahl erzwingen
##
if [ "$CONFIRM" != "yes" ]; then
    echo "Verfügbare Subscriptions:"
    az account list --output table
    echo "Geben Sie die Subscription ID ein:"
    read -r SUBSCRIPTION_ID
    
    # Setze Subscription für den Rest des Scripts
    az account set --subscription "$SUBSCRIPTION_ID"
    CURRENT_SUB=$SUBSCRIPTION_ID
fi

##
## Deployment-Parameter definieren
## Diese Ressourcen existieren bereits oder werden mit Bicep verwendet.
##
RESOURCE_GROUP="hs25-group08-pcls"
LOCATION="switzerlandnorth"
AI_FOUNDRY_NAME="aifoundry-pcls"

echo ""
echo -e "${BLUE}[3/6] Verifiziere existierende Resource Group...${NC}"

##
## Prüft, ob die Resource Group existiert
##
if ! az group show --name "$RESOURCE_GROUP" > /dev/null 2>&1; then
    echo -e "${RED}Fehler: Resource Group '$RESOURCE_GROUP' existiert nicht!${NC}"
    exit 1
fi
echo -e "${GREEN} Resource Group '$RESOURCE_GROUP' gefunden${NC}"

echo -e "${BLUE}[4/6] Validiere Bicep Template...${NC}"

##
## Validiert Syntax & Struktur der main.bicep und parameters.json
##
az deployment group validate \
    --resource-group "$RESOURCE_GROUP" \
    --template-file main.bicep \
    --parameters parameters.json \
    --parameters aiFoundryName="$AI_FOUNDRY_NAME" \
    > /dev/null 2>&1

echo -e "${GREEN}✓ Bicep Template ist valide${NC}"

echo -e "${BLUE}[5/6] Erstelle Deployment Preview (What-If)...${NC}"

##
## What-if zeigt, welche Ressourcen erstellt/gelöscht/aktualisiert werden
## Falls nicht unterstützt, wird nur eine Warnung angezeigt
##
az deployment group what-if \
    --resource-group "$RESOURCE_GROUP" \
    --template-file main.bicep \
    --parameters parameters.json \
    --parameters aiFoundryName="$AI_FOUNDRY_NAME" \
    2>/dev/null || echo "What-if konnte nicht ausgeführt werden (Preview)"

echo ""
echo -e "${YELLOW}Möchten Sie die Azure Infrastruktur deployen? (yes/no)${NC}"
read -r CONFIRM

##
## Prüfen, ob Deployment bestätigt wurde
##
if [ "$CONFIRM" = "yes" ]; then
    echo -e "${BLUE}[6/6] Deploy Azure Infrastructure...${NC}"

    ##
    ## Führt das eigentliche Bicep Deployment aus
    ## Ausgabe wird in DEPLOY_OUTPUT gespeichert
    ##
    DEPLOY_OUTPUT=$(az deployment group create \
        --resource-group "$RESOURCE_GROUP" \
        --template-file main.bicep \
        --parameters parameters.json \
        --parameters aiFoundryName="$AI_FOUNDRY_NAME" \
        --output json)

    echo -e "${GREEN} Azure Infrastructure erfolgreich deployed!${NC}"
    echo ""

    ##
    ## Extrahiere alle Bicep Outputs (automatische Variablen)
    ##
    echo -e "${BLUE}Extrahiere Deployment Outputs...${NC}"

    # Speichere volle Rohdaten zur Kontrolle
    echo "$DEPLOY_OUTPUT" > azure_deployment.json

    ##
    ## Einzelne Werte aus dem Deployment Output extrahieren
    ## - Die Namen müssen exakt den Output-Namen in main.bicep entsprechen
    ##
    COSMOSDB_ENDPOINT=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.cosmosDbEndpoint.value // empty')
    COSMOSDB_NAME=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.cosmosDbAccountName.value // empty')
    COSMOSDB_DATABASE=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.cosmosDbDatabaseName.value // empty')
    COSMOSDB_CONTAINER=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.cosmosDbContainerName.value // empty')

    FUNCTION_APP_ELIZA=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.elizaFunctionAppName.value // empty')
    FUNCTION_APP_ROBERTA=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.robertaFunctionAppName.value // empty')
    FUNCTION_APP_CONNECTING=$(echo "$DEPLOY_OUTPUT" | jq -r '.properties.outputs.connectingWorldsFunctionAppName.value // empty')

    ##
    ## Setze Default-Werte, falls Bicep sie nicht liefert
    ##
    COSMOSDB_DATABASE=${COSMOSDB_DATABASE:-"chatdb"}
    COSMOSDB_CONTAINER=${COSMOSDB_CONTAINER:-"messages"}

    echo -e "${GREEN}Wichtige Ressourcen:${NC}"
    echo "  Resource Group: $RESOURCE_GROUP"
    echo "  CosmosDB Account: $COSMOSDB_NAME"
    echo "  CosmosDB Endpoint: $COSMOSDB_ENDPOINT"
    echo "  CosmosDB Database: $COSMOSDB_DATABASE"
    echo "  CosmosDB Container: $COSMOSDB_CONTAINER"
    echo "  Function App Eliza: $FUNCTION_APP_ELIZA"
    echo "  Function App Roberta: $FUNCTION_APP_ROBERTA"
    echo "  Function App Connecting Worlds: $FUNCTION_APP_CONNECTING"
    echo ""

    ##
    ## Abruf des CosmosDB Secrets (Primary Key)
    ##
    echo -e "${BLUE}Hole CosmosDB Connection String...${NC}"

    COSMOSDB_KEY=$(az cosmosdb keys list \
        --resource-group "$RESOURCE_GROUP" \
        --name "$COSMOSDB_NAME" \
        --type keys \
        --query primaryMasterKey \
        --output tsv 2>/dev/null || echo "")

    ##
    ## Falls der Key nicht automatisch abrufbar ist → Benutzer fragen
    ##
    if [ -z "$COSMOSDB_KEY" ]; then
        echo -e "${YELLOW} CosmosDB Key konnte nicht automatisch geholt werden${NC}"
        echo "Bitte manuell aus dem Azure Portal kopieren."
        read -p "Geben Sie den CosmosDB Primary Key ein: " COSMOSDB_KEY
    fi

    ##
    ## Speichere alle Azure Konfigurationen für spätere Scripts
    ##
    cat > azure_config.env << EOF
# Azure Configuration (auto-generated by 02_deploy_azure.sh)
export RESOURCE_GROUP=$RESOURCE_GROUP
export LOCATION=$LOCATION
export SUBSCRIPTION_ID=$CURRENT_SUB

# CosmosDB Configuration
export COSMOSDB_ENDPOINT=$COSMOSDB_ENDPOINT
export COSMOSDB_KEY=$COSMOSDB_KEY
export COSMOSDB_NAME=$COSMOSDB_NAME
export COSMOSDB_DATABASE=$COSMOSDB_DATABASE
export COSMOSDB_CONTAINER=$COSMOSDB_CONTAINER

# Function Apps
export FUNCTION_APP_ELIZA=$FUNCTION_APP_ELIZA
export FUNCTION_APP_ROBERTA=$FUNCTION_APP_ROBERTA
export FUNCTION_APP_CONNECTING=$FUNCTION_APP_CONNECTING

# AI Foundry
export AI_FOUNDRY_NAME=$AI_FOUNDRY_NAME
EOF

    echo -e "${GREEN} Konfiguration gespeichert in: azure_config.env${NC}"

    ##
    ## Verifiziere CosmosDB Zugriff
    ##
    echo -e "${BLUE}Teste CosmosDB Verbindung...${NC}"
    if az cosmosdb database show \
        --resource-group "$RESOURCE_GROUP" \
        --name "$COSMOSDB_NAME" \
        --database-name "$COSMOSDB_DATABASE" \
        > /dev/null 2>&1; then
        echo -e "${GREEN} CosmosDB Verbindung erfolgreich${NC}"
    else
        echo -e "${YELLOW} CosmosDB Verbindung konnte nicht verifiziert werden${NC}"
    fi

else
    echo -e "${RED}Deployment abgebrochen.${NC}"
    exit 1
fi

##
## Zurück zum Hauptverzeichnis
##
cd ../..

echo -e "${GREEN}================================================${NC}"
echo -e "${GREEN}Azure Deployment abgeschlossen!${NC}"
echo -e "${GREEN}================================================${NC}"
echo ""
echo "Nächste Schritte:"
echo "1. Function Apps deployen: ./03_publish_functions.sh"
echo "2. Daten migrieren: ./04_migrate_data.sh"
echo ""
echo -e "${YELLOW}Hinweis: azure_config.env speichert alle Azure Werte für Migrationsscripts.${NC}"
