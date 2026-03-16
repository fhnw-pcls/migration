#  PCLS Migration – AWS → Azure

Dieser Ordner enthält alle Skripte für die Migration des Chatbot-Systems von **AWS** zu **Azure**.  
Die Migration ist vollständig automatisiert – es müssen nur **vier Skripte** ausgeführt werden.

---
---

#  Migrations-Workflow (vereinfacht)

Die Migration erfolgt in **4 Schritten**:

---

## 1. AWS Infrastruktur bereitstellen 

Nur ausführen, wenn AWS Infrastruktur **neu erstellt** werden muss.

```bash
./01_deploy_aws.sh
```
hier wichtig: 
gitlab user und gitlab token eingeben.

## 2. Azure Infrastruktur bereitstellen 

Nur ausführen, wenn Azure Infrastruktur **neu erstellt** werden muss.

```bash
./02_deploy_azure.sh
```

## 3. Functions auf Azure publishen 

```bash
./03_publish_functions.sh
```

## 4. Migration ausführen 

Migration von aws -> Azure mit db
```bash
./06_complete_migration.sh
```

hier wichtig:
- bei https// folgendes eingeben: <Standarddomäne der main Funktion>
- bei txt : <Den Validierungsschlüssel der Customer domain von der Funktion auf azure>

