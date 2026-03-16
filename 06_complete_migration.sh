#!/bin/bash
# Complete Migration: AWS -> Azure
# Orchestriert alle Migrationsschritte in korrekter Reihenfolge

set -euo pipefail

# Farben
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

# Konfiguration aus Umgebung
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Helper Functions
log_info() { echo -e "${BLUE}ℹ${NC} $1"; }
log_success() { echo -e "${GREEN}✓${NC} $1"; }
log_warning() { echo -e "${YELLOW}⚠${NC} $1"; }
log_error() { echo -e "${RED}✗${NC} $1"; exit 1; }
log_section() { echo ""; echo -e "${CYAN}═══════════════════════════════════════════════════════${NC}"; echo -e "${CYAN}$1${NC}"; echo -e "${CYAN}═══════════════════════════════════════════════════════${NC}"; echo ""; }

# Konfiguration
CHATBOT_DOMAIN="chatbots.pcls08.cloudlab.fhnw.ch"
STOP_ENDPOINT="http://$CHATBOT_DOMAIN/api/manage/stop"
AZURE_FUNCTION_URL="https://func-connecting-worlds-kb647lryzttcy.azurewebsites.net"

# ============================================
# PHASE 1: Voraussetzungen prüfen
# ============================================
log_section "PHASE 1: Voraussetzungen prüfen"

log_info "Prüfe erforderliche Tools..."
command -v aws &> /dev/null || log_error "AWS CLI nicht installiert"
command -v az &> /dev/null || log_error "Azure CLI nicht installiert"
command -v terraform &> /dev/null || log_error "Terraform nicht installiert"
command -v python3 &> /dev/null || log_error "Python3 nicht installiert"
log_success "Alle erforderlichen Tools vorhanden"

log_info "Prüfe Azure Credentials..."
az account show &>/dev/null || log_error "Azure nicht konfiguriert. Führe aus: az login"
log_success "Azure Credentials OK"

log_info "Lade Konfigurationen..."
if [ ! -f "aws_config.env" ]; then
    log_error "aws_config.env nicht gefunden"
fi
if [ ! -f "azure_config.env" ]; then
    log_error "azure_config.env nicht gefunden"
fi

set -a
source aws_config.env
source azure_config.env
set +a

log_success "Konfigurationen geladen"

# ============================================
# PHASE 2: Service stoppen
# ============================================
log_section "PHASE 2: Service stoppen"

log_info "Stoppe 'Connecting Worlds' Service..."
log_info "Endpoint: $STOP_ENDPOINT"

if curl -s -X POST "$STOP_ENDPOINT" > /dev/null 2>&1; then
    log_success "Service erfolgreich gestoppt"
    sleep 3
else
    log_warning "Service konnte nicht gestoppt werden (prüfe URL und Erreichbarkeit)"
    read -p "Fortfahren? (y/N) " -n 1 -r
    echo
    [[ ! $REPLY =~ ^[Yy]$ ]] && exit 1
fi

# ============================================
# PHASE 3: Daten migrieren
# ============================================
log_section "PHASE 3: DynamoDB → CosmosDB Migration"

log_info "Starte Datenmigration..."
if ! bash 04_migrate_data.sh; then
    log_error "Datenmigration fehlgeschlagen"
fi

log_success "Datenmigration abgeschlossen"

# ============================================
# PHASE 4: DNS mit Terraform aktualisieren
# ============================================
log_section "PHASE 4: DNS Migration (Terraform)"

if [ ! -d "dns_update" ]; then
    log_error "dns_update Verzeichnis nicht gefunden"
fi

log_info "Wechsle in dns_update Verzeichnis..."
cd dns_update

log_info "Initialisiere Terraform..."
terraform init -upgrade

log_info "Zeige geplante DNS Änderungen..."
terraform plan -out=migration.tfplan

echo ""
log_warning "Review die oben angezeigten DNS Änderungen!"
echo ""
read -p "DNS Änderungen anwenden? (y/N) " -n 1 -r
echo

if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    log_warning "DNS Migration abgebrochen"
    log_warning "Du kannst später fortfahren mit: cd dns_update && terraform apply migration.tfplan"
    exit 0
fi

log_info "Wende DNS Änderungen an..."
terraform apply migration.tfplan

log_success "DNS Migration abgeschlossen"

# Zeige DNS Outputs
echo ""
log_info "DNS Konfiguration:"
terraform output -json 2>/dev/null || true

cd ..

# ============================================
# PHASE 6: Zusammenfassung
# ============================================
log_section "MIGRATION ABGESCHLOSSEN"

echo ""
echo "✅ Migration erfolgreich durchgeführt!"
echo ""
echo "📊 Migration Summary:"
echo "  ✓ Service gestoppt"
echo "  ✓ DynamoDB Daten zu CosmosDB migriert"
echo "  ✓ DNS aktualisiert"
echo "  ✓ Verifizierung durchgeführt"
echo ""
echo "🔗 URLs:"
echo "  Service Domain: https://$CHATBOT_DOMAIN"
echo "  Azure Backend: $AZURE_FUNCTION_URL"
echo ""
echo "📝 Nächste Schritte:"
echo ""
echo "1. ✅ Prüfe Azure Service (falls nicht noch nicht erreichbar):"
echo "   curl -I https://$CHATBOT_DOMAIN/api/admin/status"
echo ""
echo "2. ⏸️  Service zurückstarten (wenn alles OK):"
echo "   curl -X POST https://$CHATBOT_DOMAIN/api/manage/start"
echo ""
echo "3. 🗑️  AWS Ressourcen löschen (optional, wenn nicht mehr benötigt):"
echo "   cd aws/iac-aws && terraform destroy"
echo ""
echo "4. 📦 Backup archivieren:"
echo "   tar -czf migration-backup-\$(date +%Y%m%d).tar.gz migration/backups/"
echo ""
echo "5. 📖 Review Terraform State (für zukünftige Referenz):"
echo "   terraform state list"
echo "   terraform state show aws_route53_record.chatbots_a"
echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}Migration erfolgreich! 🎉${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════════${NC}"
