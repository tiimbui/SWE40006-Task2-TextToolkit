#!/usr/bin/env bash
# SWE40006 Task 2 - Script 2 of 3 - Verify deployment and collect evidence
# Run AFTER publishing both applications from your IDEs.
set -uo pipefail

[ -f deployment-record.json ] || { echo 'deployment-record.json not found. Run script 1 first.'; exit 1; }
# encoding='utf-8-sig' strips the byte-order mark that Windows PowerShell 5.1
# writes, so this reads a record produced by either script family.
J() { python3 -c "import json;print(json.load(open('deployment-record.json',encoding='utf-8-sig'))['$1'])"; }

TRANSCRIPT="evidence-verification-$(date '+%Y%m%d-%H%M%S').txt"
exec > >(tee "$TRANSCRIPT") 2>&1

CS_URL=$(J csAppUrl);     PHP_URL=$(J phpAppUrl)
CS_H=$(J csHealthUrl);    PHP_H=$(J phpHealthUrl)
CS_APP=$(J csAppName);    RG=$(J resourceGroup)

section() { printf '\n=== %s ===\n' "$1"; }
probe() {  # label url  -> prints status, sets BODY
  local code
  BODY=$(curl -s -m 60 -w '\n%{http_code}' "$2") || { echo "  $1  request failed"; return 1; }
  code=$(echo "$BODY" | tail -1); BODY=$(echo "$BODY" | sed '$d')
  printf '  %-22s HTTP %s  %s\n' "$1" "$code" "$2"
  LAST_CODE=$code
}

echo "SWE40006 Task 2 - deployment verification"
echo "Run at $(date -u '+%Y-%m-%d %H:%M:%SZ')"
echo "Subscription: $(J subscriptionName)"
echo "Resource group: ${RG}  Region: $(J location)  Tier: $(J planTier)"

section '1. Both applications are publicly reachable'
probe 'C# application'  "$CS_URL";  CS_BODY=$BODY
probe 'PHP application' "$PHP_URL"; PHP_BODY=$BODY

section '2. App Settings reached the applications'
for pair in "C# :$CS_BODY" "PHP:$PHP_BODY"; do
  name=${pair%%:*}; html=${pair#*:}
  echo "$html" | grep -oE 'Limit: [0-9]+ characters'      | head -1 | sed "s/^/  ${name} /"
  echo "$html" | grep -oE 'Served by: <strong>[^<]+'      | head -1 | sed "s/^/  ${name} /"
done
echo '  A limit of 1200 rather than 5000 proves the Azure App Setting overrode'
echo '  the value compiled into the deployment, with no rebuild.'

section '3. Health endpoints in the healthy state'
probe 'C#  /health'     "$CS_H"
probe 'PHP /health.php' "$PHP_H"; echo "$BODY"

section '4. Fault injection - the probe must DETECT a broken configuration'
echo '  Setting TextToolkit__MaxInputLength to 0 on the C# app...'
az webapp config appsettings set --name "$CS_APP" --resource-group "$RG" \
  --settings 'TextToolkit__MaxInputLength=0' --only-show-errors >/dev/null
echo '  Waiting 60s for the restart...'; sleep 60
probe 'C# /health (broken)' "$CS_H"
if [ "${LAST_CODE:-0}" = '503' ]; then
  echo '  CONFIRMED: 503 Unhealthy while the app is still running.'
  echo '  That is the difference between "alive" and "correctly configured".'
else
  echo "  Expected 503, received ${LAST_CODE:-?}. If still restarting, reload /health in a browser."
fi
read -r -p '
  Press Enter once you have screenshotted the 503, to restore the setting...'
az webapp config appsettings set --name "$CS_APP" --resource-group "$RG" \
  --settings 'TextToolkit__MaxInputLength=1200' --only-show-errors >/dev/null
echo '  Restored. Waiting 60s...'; sleep 60
probe 'C# /health (restored)' "$CS_H"

section '5. Cross-runtime equivalence'
cat > sample-input.txt <<'SAMPLE'
Deployment engineering is the practice of getting software from a developer machine into a production environment reliably. It covers packaging, configuration, release and monitoring.

Cloud platforms changed deployment because infrastructure became configuration. A deployment engineer now cares about configuration drift, observability and cost as much as about the build itself.
SAMPLE
echo '  Paste sample-input.txt into BOTH live apps and screenshot the results side by side.'
echo '  Expected from both: 50 words, 4 sentences, 2 paragraphs, 0.21 minutes'
echo '  reading time, and "infrastructure" as the longest word. The character count'
echo '  will read 383 in both apps: browsers submit CRLF line endings. Both apps'
echo '  receive the same submission, so both report the same number.'
echo '  That single screenshot is your strongest High Distinction evidence.'

section '6. Deployed file structure'
echo "  Open, sign in, then Debug console > Bash:  ls -la /home/site/wwwroot"
echo "  C#  $(J csKuduUrl)"
echo "  PHP $(J phpKuduUrl)"

section '7. Resource inventory'
az resource list --resource-group "$RG" --query "[].{Name:name, Type:type, Location:location}" -o table

printf '\nTranscript saved to %s\n' "$TRANSCRIPT"
