#!/usr/bin/env bash
# SWE40006 Task 2 - Script 3 of 3 - Stop or delete all Azure resources
# Run ONLY after every screenshot is saved and your report records the URLs.
set -uo pipefail
[ -f deployment-record.json ] || { echo 'deployment-record.json not found.'; exit 1; }
# encoding='utf-8-sig' strips the byte-order mark that Windows PowerShell 5.1
# writes, so this reads a record produced by either script family.
J() { python3 -c "import json;print(json.load(open('deployment-record.json',encoding='utf-8-sig'))['$1'])"; }
RG=$(J resourceGroup); CS=$(J csAppName); PHP=$(J phpAppName)

printf '\nResource group: %s\n  C#  %s\n  PHP %s\n\n' "$RG" "$(J csAppUrl)" "$(J phpAppUrl)"
echo 'Choose:'
echo '  1  Stop both apps    - keeps resources and URLs, costs nothing on F1'
echo '  2  Delete everything - removes the resource group permanently'
echo '  3  Cancel'
read -r -p $'\nEnter 1, 2 or 3: ' choice

case "$choice" in
  1) az webapp stop --name "$CS"  --resource-group "$RG" --only-show-errors
     az webapp stop --name "$PHP" --resource-group "$RG" --only-show-errors
     echo $'\nBoth apps stopped; they now return HTTP 403 "web app is stopped".'
     echo 'Screenshot that page - it is the Credit-level deactivation evidence.'
     echo "Restart with:  az webapp start --name ${CS} --resource-group ${RG}" ;;
  2) read -r -p "Type the resource group name to confirm: " confirm
     [ "$confirm" = "$RG" ] || { echo 'Name did not match. Nothing deleted.'; exit 1; }
     az group delete --name "$RG" --yes --no-wait --only-show-errors
     echo $'\nDeletion started in the background. Check with: az group list -o table' ;;
  *) echo $'\nCancelled. Nothing changed.' ;;
esac
