#!/bin/bash
set -e

echo "================================================"
echo "Publish Bots to Azure"
echo "================================================"
echo ""

# Farben für Output
GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
NC='\033[0m' 



# Publish Eliza
echo -e "${BLUE}[2/3] Publish Eliza...${NC}"
cd ../azure/bots/eliza
mvn clean package -DskipTests > /dev/null 2>&1
cd target/azure-functions/eliza
func azure functionapp publish func-eliza-kb647lryzttcy
echo -e "${GREEN} Eliza published${NC}"
echo ""

# Publish Roberta
echo -e "${BLUE}[3/3] Publish Roberta...${NC}"
cd ../../../roberta/src/roberta
func azure functionapp publish func-roberta-kb647lryzttcy
echo -e "${GREEN} Roberta published${NC}"
echo ""

# Publish Connecting Worlds
echo -e "${BLUE}[1/3] Publish Connecting Worlds...${NC}"
cd ../../../../connecting-worlds
mvn clean package -DskipTests > /dev/null 2>&1
cd target/azure-functions/connecting-worlds
func azure functionapp publish func-connecting-worlds-kb647lryzttcy
echo -e "${GREEN} Connecting Worlds published${NC}"
echo ""

echo "================================================"
echo -e "${GREEN}All bots published successfully!${NC}"
echo "================================================"
