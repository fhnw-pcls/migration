#!/usr/bin/env python3
"""
Migration Script: AWS DynamoDB -> Azure CosmosDB
Konvertiert DynamoDB Items (AWS Format) zu CosmosDB Format
"""
import boto3
import sys
import json
from azure.cosmos import CosmosClient
from decimal import Decimal
import logging
from datetime import datetime
 
# Logging konfigurieren
logging.basicConfig(level=logging.INFO, format='%(levelname)s: %(message)s')
logger = logging.getLogger(__name__)
 
class DecimalEncoder(json.JSONEncoder):
    """Konvertiert Decimal zu Float für JSON"""
    def default(self, obj):
        if isinstance(obj, Decimal):
            return float(obj)
        return super(DecimalEncoder, self).default(obj)
 
def parse_dynamodb_item(item):
    """
    Konvertiert DynamoDB Item Format zu normalem Python Dict
    
    DynamoDB Format:
    {
        "conversation_id": {"S": "main-conversation"},
        "timestamp": {"N": "1763813348012"},
        "message": {"S": "hello"},
        ...
    }
    
    Zu:
    {
        "conversation_id": "main-conversation",
        "timestamp": 1763813348012,
        "message": "hello",
        ...
    }
    """
    parsed = {}
    
    for key, value in item.items():
        if isinstance(value, dict):
            # DynamoDB typed value
            if 'S' in value:  # String
                parsed[key] = value['S']
            elif 'N' in value:  # Number
                parsed[key] = int(value['N']) if '.' not in value['N'] else float(value['N'])
            elif 'B' in value:  # Binary
                parsed[key] = value['B']
            elif 'SS' in value:  # String Set
                parsed[key] = list(value['SS'])
            elif 'NS' in value:  # Number Set
                parsed[key] = [float(n) for n in value['NS']]
            elif 'BS' in value:  # Binary Set
                parsed[key] = list(value['BS'])
            elif 'M' in value:  # Map
                parsed[key] = parse_dynamodb_item(value['M'])
            elif 'L' in value:  # List
                parsed[key] = [parse_dynamodb_item({'_': v})['_'] for v in value['L']]
            elif 'NULL' in value:  # NULL
                parsed[key] = None
            elif 'BOOL' in value:  # Boolean
                parsed[key] = value['BOOL']
        else:
            # Bereits geparst
            parsed[key] = value
    
    return parsed
 
def transform_to_cosmosdb(dynamodb_item):
    """
    Transformiert DynamoDB Item zu CosmosDB Format
    
    Anforderungen für CosmosDB:
    1. "id" Feld ist erforderlich (eindeutige Kennung)
    2. "conversation_id" ist Partition Key
    3. Timestamp als Number (Millisekunden seit Epoch)
    """
    cosmos_item = {}
    
    # Kopiere alle Felder
    cosmos_item.update(dynamodb_item)
    
    # Stelle sicher conversation_id existiert (Partition Key)
    if 'conversation_id' not in cosmos_item:
        cosmos_item['conversation_id'] = 'main-conversation'
    
    # Konvertiere timestamp zu Number wenn nötig
    if 'timestamp' in cosmos_item:
        timestamp = cosmos_item['timestamp']
        if isinstance(timestamp, str):
            cosmos_item['timestamp'] = int(timestamp)
        else:
            cosmos_item['timestamp'] = int(timestamp)
    else:
        # Fallback: Nutze created_at oder aktuelle Zeit
        if 'created_at' in cosmos_item:
            cosmos_item['timestamp'] = int(datetime.fromisoformat(
                cosmos_item['created_at'].replace('Z', '+00:00')
            ).timestamp() * 1000)
        else:
            cosmos_item['timestamp'] = int(datetime.now().timestamp() * 1000)
    
    # Generiere id aus conversation_id + timestamp (eindeutig)
    if 'id' not in cosmos_item:
        cosmos_item['id'] = f"{cosmos_item['conversation_id']}-{cosmos_item['timestamp']}"
    
    # Stelle sicher message existiert (auch wenn leer)
    if 'message' not in cosmos_item:
        cosmos_item['message'] = ""
    
    # Entferne created_at (redundant zu timestamp)
    cosmos_item.pop('created_at', None)
    
    return cosmos_item
 
def delete_all_cosmosdb_items(container):
    """
    Löscht alle Dokumente aus CosmosDB Container
    """
    print(f" Lösche bestehende Einträge aus CosmosDB...")
    
    try:
        # Lese alle Items
        query = "SELECT * FROM c"
        items = list(container.query_items(query=query, enable_cross_partition_query=True))
        
        deleted_count = 0
        for item in items:
            try:
                container.delete_item(item=item['id'], partition_key=item.get('conversation_id', 'main-conversation'))
                deleted_count += 1
            except Exception as e:
                logger.warning(f"Konnte Item {item['id']} nicht löschen: {str(e)}")
        
        print(f"   ✓ {deleted_count} Einträge gelöscht")
        return deleted_count
    except Exception as e:
        print(f"    Fehler beim Löschen: {str(e)}")
        print(f"   Fortfahren mit upsert...")
        return 0
 
def migrate_dynamodb_to_cosmosdb(
    aws_region, dynamodb_table,
    cosmos_endpoint, cosmos_key, cosmos_database, cosmos_container
):
    """
    Migriert Daten von DynamoDB zu CosmosDB
    Ersetzt alle bestehenden Einträge in CosmosDB mit neuen Daten aus DynamoDB
    """
    print(f"\n{'='*70}")
    print(f" Migration: AWS DynamoDB -> Azure CosmosDB")
    print(f"   (Bestehende CosmosDB Einträge werden ERSETZT)")
    print(f"{'='*70}\n")
    
    try:
        # AWS DynamoDB Client
        print(f" Verbinde zu DynamoDB...")
        print(f"   Region: {aws_region}")
        print(f"   Tabelle: {dynamodb_table}")
        
        dynamodb = boto3.client('dynamodb', region_name=aws_region)
        
        # Test DynamoDB Zugriff
        try:
            dynamodb.describe_table(TableName=dynamodb_table)
            print(f"    Verbindung erfolgreich\n")
        except Exception as e:
            print(f"    Fehler: {str(e)}")
            print(f"   Überprüfe: AWS Credentials, Region, Tabellennamen")
            sys.exit(1)
        
        # Azure CosmosDB Client
        print(f" Verbinde zu CosmosDB...")
        print(f"   Endpoint: {cosmos_endpoint}")
        print(f"   Datenbank: {cosmos_database}")
        print(f"   Container: {cosmos_container}")
        
        try:
            cosmos_client = CosmosClient(cosmos_endpoint, cosmos_key)
            database = cosmos_client.get_database_client(cosmos_database)
            container = database.get_container_client(cosmos_container)
            
            # Test CosmosDB Zugriff
            container.read()
            print(f"    Verbindung erfolgreich\n")
        except Exception as e:
            print(f"    Fehler: {str(e)}")
            print(f"   Überprüfe: Endpoint, Key, Datenbankname, Containername")
            sys.exit(1)
        
        # Lösche alle bestehenden Einträge in CosmosDB
        print(f"\n Vorbereitung für Replace...")
        deleted = delete_all_cosmosdb_items(container)
        print(f"    Container vorbereitet\n")
        
        # Scan DynamoDB Table (nutze low-level client für vollständige Kontrolle)
        print(f" Scanne DynamoDB Tabelle...")
        items = []
        
        # Handle Pagination
        try:
            paginator = dynamodb.get_paginator('scan')
            page_iterator = paginator.paginate(TableName=dynamodb_table)
            
            for page in page_iterator:
                items.extend(page.get('Items', []))
            
            total_items = len(items)
            print(f"    Gefunden: {total_items} Items\n")
            
            if total_items == 0:
                print(f"  Keine Items zum Migrieren gefunden")
                return 0, 0
                
        except Exception as e:
            print(f"    Fehler beim Scannen: {str(e)}")
            sys.exit(1)
        
        # Migriere Items
        print(f" Transformiere und migriere Items zu CosmosDB...\n")
        migrated = 0
        failed = 0
        failed_items = []
        
        for idx, dynamodb_item in enumerate(items, 1):
            try:
                # Konvertiere DynamoDB Format zu normalem Python Dict
                parsed_item = parse_dynamodb_item(dynamodb_item)
                
                # Transformiere zu CosmosDB Format
                cosmos_item = transform_to_cosmosdb(parsed_item)
                
                # Upsert in CosmosDB (insert oder update)
                container.upsert_item(body=cosmos_item)
                
                migrated += 1
                
                # Progress output (alle 10% oder letztes Item)
                if total_items > 0 and (idx % max(1, total_items // 10) == 0 or idx == total_items):
                    progress = (idx / total_items) * 100
                    print(f"   [{progress:5.1f}%] {idx:4d}/{total_items:4d} Items verarbeitet")
                
            except Exception as e:
                failed += 1
                failed_items.append({
                    'index': idx,
                    'conversation_id': dynamodb_item.get('conversation_id', {}).get('S', 'unknown'),
                    'error': str(e)
                })
                logger.debug(f"   Item {idx} fehlgeschlagen: {str(e)}")
        
        # Zusammenfassung
        print(f"\n{'='*70}")
        print(f" Migration abgeschlossen!")
        print(f"{'='*70}")
        print(f"   Erfolgreich migriert: {migrated}")
        if failed > 0:
            print(f"   Fehler: {failed}")
        print(f"   Gesamt: {total_items}")
        
        if failed > 0:
            print(f"\n  Fehlerhafte Items:")
            for item in failed_items[:5]:  # Zeige max 5 Fehler
                print(f"   [{item['index']}] Conversation: {item['conversation_id']}")
                print(f"       Fehler: {item['error']}")
            if len(failed_items) > 5:
                print(f"   ... und {len(failed_items) - 5} weitere")
        
        return migrated, failed
        
    except KeyboardInterrupt:
        print(f"\n\n  Migration unterbrochen!")
        sys.exit(1)
    except Exception as e:
        print(f"\n Kritischer Fehler: {str(e)}")
        sys.exit(1)
 
if __name__ == "__main__":
    import os
    
    # Konfiguration aus Umgebungsvariablen
    aws_region = os.getenv('AWS_REGION', 'eu-central-1')
    dynamodb_table = os.getenv('DYNAMODB_TABLE', 'pcls-chat-messages')
    cosmos_endpoint = os.getenv('COSMOSDB_ENDPOINT')
    cosmos_key = os.getenv('COSMOSDB_KEY')
    cosmos_database = os.getenv('COSMOSDB_DATABASE', 'chatdb')
    cosmos_container = os.getenv('COSMOSDB_CONTAINER', 'messages')
    
    # Validiere Konfiguration
    if not cosmos_endpoint or not cosmos_key:
        print(" Fehler: CosmosDB Credentials nicht gesetzt!")
        print("   Überprüfe Umgebungsvariablen:")
        print("   - COSMOSDB_ENDPOINT")
        print("   - COSMOSDB_KEY")
        sys.exit(1)
    
    # Starte Migration
    migrate_dynamodb_to_cosmosdb(
        aws_region, dynamodb_table,
        cosmos_endpoint, cosmos_key, cosmos_database, cosmos_container
    )
