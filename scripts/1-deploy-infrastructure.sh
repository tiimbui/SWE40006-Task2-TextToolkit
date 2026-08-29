#!/usr/bin/env bash
# SWE40006 Deployment Portfolio Task 2
# Script 1 of 3 - Provision all Azure infrastructure (Bash / Azure Cloud Shell)
#
# Identical to 1-deploy-infrastructure.ps1. Use this one if you would rather
# not install the Azure CLI locally: open https://shell.azure.com, choose Bash,
# upload this file, then run  bash 1-deploy-infrastructure.sh
set -euo pipefail

RESOURCE_GROUP='SWE40006-Task2'
LOCATION='australiaeast'
PLAN_NAME='swe40006-plan'
WORKSPACE_NAME='swe40006-logs'
INSIGHTS_NAME='texttoolkit-insights'
SUFFIX=$(( RANDOM % 90000 + 10000 ))
CS_APP="texttoolkit-cs-${SUFFIX}"
PHP_APP="texttoolkit-php-${SUFFIX}"

step() { printf '\n[%s] %s\n' "$1" "$2"; }
ok()   { printf '    OK  %s\n' "$1"; }

step 0 'Checking prerequisites'
command -v az >/dev/null || { echo 'Azure CLI not found.'; exit 1; }
az account show -o json > evidence-subscription.json 2>/dev/null || {
  echo "Not signed in. Run 'az login' first."; exit 1; }
# A student account often sees more than one subscription: their own, plus one
# or more the university administers. Deploying into a university-administered
# subscription fails on policy or RBAC with a confusing error, so pick
# deliberately rather than accepting whatever the CLI defaults to.
CURRENT_ID=$(az account show --query id -o tsv)
echo '    Subscriptions visible to this account:'
az account list --all --query "[].{Name:name, Id:id}" -o tsv | while IFS=$'\t' read -r n i; do
  if [ "$i" = "$CURRENT_ID" ]; then printf '      * %s\n' "$n"; else printf '        %s\n' "$n"; fi
done
STUDENT_ID=$(az account list --all --query "[?contains(to_string(name),'Student')].id | [0]" -o tsv 2>/dev/null || true)
if [ -n "${STUDENT_ID:-}" ] && [ "$STUDENT_ID" != "$CURRENT_ID" ] && [ "$STUDENT_ID" != 'None' ]; then
  echo '    Switching to your own student subscription.'
  az account set --subscription "$STUDENT_ID"
fi

SUB_NAME=$(az account show --query name -o tsv)
SUB_ID=$(az account show --query id -o tsv)
case "$SUB_NAME" in
  *Student*|*student*|*Free*|*free*|*Pay-As-You-Go*)
    ;;
  *)
    echo "    WARNING  '${SUB_NAME}' does not look like a personal subscription."
    read -r -p '    Continue anyway? (y/N): ' go
    [ "$go" = 'y' ] || { echo 'Cancelled. Run: az account set --subscription <name>'; exit 1; }
    ;;
esac
ok "Subscription: ${SUB_NAME}"
ok "Subscription id: ${SUB_ID}"

az config set extension.use_dynamic_install=yes_without_prompt --only-show-errors >/dev/null 2>&1 || true

step 1 'Discovering available Linux runtimes'
RUNTIMES=$(az webapp list-runtimes --os-type linux -o tsv)
# '|| true' matters here: under 'set -e' a failing grep would exit the script
# immediately and the friendly messages below could never print.
DOTNET_RUNTIME=$(echo "$RUNTIMES" | grep -x 'DOTNETCORE:8.0' || echo "$RUNTIMES" | grep '^DOTNETCORE:' | head -1 || true)
PHP_RUNTIME=$(echo "$RUNTIMES" | grep '^PHP:8' | head -1 || echo "$RUNTIMES" | grep '^PHP:' | head -1 || true)
[ -n "$DOTNET_RUNTIME" ] || { echo 'No .NET runtime available.'; exit 1; }
[ -n "$PHP_RUNTIME" ]    || { echo 'No PHP runtime available.'; exit 1; }
ok ".NET runtime : ${DOTNET_RUNTIME}"
ok "PHP runtime  : ${PHP_RUNTIME}"
[ "$DOTNET_RUNTIME" = 'DOTNETCORE:8.0' ] || \
  echo "    NOTE  .NET 8 not offered; retarget your project to ${DOTNET_RUNTIME} to avoid a 500.30 failure."

step 2 "Creating resource group ${RESOURCE_GROUP}"
az group create --name "$RESOURCE_GROUP" --location "$LOCATION" --only-show-errors >/dev/null
ok 'Resource group ready'

step 3 "Creating Linux App Service Plan ${PLAN_NAME} (Free F1)"
az appservice plan create --name "$PLAN_NAME" --resource-group "$RESOURCE_GROUP" \
  --location "$LOCATION" --is-linux --sku F1 --only-show-errors >/dev/null
ok 'One plan will host both applications'

step 4 "Creating web app ${CS_APP} (${DOTNET_RUNTIME})"
az webapp create --name "$CS_APP" --resource-group "$RESOURCE_GROUP" --plan "$PLAN_NAME" \
  --runtime "$DOTNET_RUNTIME" --only-show-errors >/dev/null
ok "https://${CS_APP}.azurewebsites.net"

step 5 "Creating web app ${PHP_APP} (${PHP_RUNTIME})"
az webapp create --name "$PHP_APP" --resource-group "$RESOURCE_GROUP" --plan "$PLAN_NAME" \
  --runtime "$PHP_RUNTIME" --only-show-errors >/dev/null
ok "https://${PHP_APP}.azurewebsites.net"

# ASP.NET Core needs a DOUBLE underscore to map a flat environment variable onto
# a nested configuration section. PHP reads getenv() directly and uses upper snake case.
step 6 'Applying App Settings to the C# app'
az webapp config appsettings set --name "$CS_APP" --resource-group "$RESOURCE_GROUP" --only-show-errors \
  --settings 'TextToolkit__MaxInputLength=1200' 'TextToolkit__WordsPerMinute=238' \
             'TextToolkit__EnvironmentLabel=Azure App Service (Linux) - C#' >/dev/null
ok '1200, not the file default of 5000, so the override is visible on the page'

step 7 'Applying App Settings to the PHP app'
az webapp config appsettings set --name "$PHP_APP" --resource-group "$RESOURCE_GROUP" --only-show-errors \
  --settings 'TEXTTOOLKIT_MAX_INPUT_LENGTH=1200' 'TEXTTOOLKIT_WORDS_PER_MINUTE=238' \
             'TEXTTOOLKIT_ENVIRONMENT_LABEL=Azure App Service (Linux) - PHP' >/dev/null
ok 'Same three settings, PHP naming convention'

step 8 'Enabling health check probes'
az webapp config set --name "$CS_APP" --resource-group "$RESOURCE_GROUP" \
  --generic-configurations 'healthCheckPath=/health' --only-show-errors >/dev/null
az webapp config set --name "$PHP_APP" --resource-group "$RESOURCE_GROUP" \
  --generic-configurations 'healthCheckPath=/health.php' --only-show-errors >/dev/null
ok 'C# -> /health   PHP -> /health.php'

step 9 'Enabling application and web server logging'
az webapp log config --name "$CS_APP" --resource-group "$RESOURCE_GROUP" \
  --application-logging filesystem --level information --web-server-logging filesystem --only-show-errors >/dev/null
az webapp log config --name "$PHP_APP" --resource-group "$RESOURCE_GROUP" \
  --web-server-logging filesystem --only-show-errors >/dev/null
ok 'Filesystem app logging self-disables after 12 hours - capture evidence today'

step 10 "Creating Log Analytics workspace ${WORKSPACE_NAME}"
az monitor log-analytics workspace create --workspace-name "$WORKSPACE_NAME" \
  --resource-group "$RESOURCE_GROUP" --location "$LOCATION" --only-show-errors >/dev/null
WORKSPACE_ID=$(az monitor log-analytics workspace show --workspace-name "$WORKSPACE_NAME" \
  --resource-group "$RESOURCE_GROUP" --query id -o tsv)
ok 'Workspace ready'

step 11 "Creating Application Insights ${INSIGHTS_NAME}"
az monitor app-insights component create --app "$INSIGHTS_NAME" --resource-group "$RESOURCE_GROUP" \
  --location "$LOCATION" --application-type web --kind web --workspace "$WORKSPACE_ID" --only-show-errors >/dev/null
CONN=$(az monitor app-insights component show --app "$INSIGHTS_NAME" \
  --resource-group "$RESOURCE_GROUP" --query connectionString -o tsv)
ok 'Component created'

# All four settings are required on Linux; the agent version is ~3 (Windows uses ~2).
# PHP is deliberately absent: auto-instrumentation supports .NET, Java, Node.js
# and Python only, so the PHP app is monitored by an availability test instead.
step 12 'Attaching auto-instrumentation to the C# app'
az webapp config appsettings set --name "$CS_APP" --resource-group "$RESOURCE_GROUP" --only-show-errors \
  --settings "APPLICATIONINSIGHTS_CONNECTION_STRING=${CONN}" \
             'ApplicationInsightsAgent_EXTENSION_VERSION=~3' \
             'XDT_MicrosoftApplicationInsights_Mode=recommended' \
             'XDT_MicrosoftApplicationInsights_PreemptSdk=1' >/dev/null
ok 'Agent attached with no code change and no added package'

step 13 'Writing deployment record'
cat > deployment-record.json <<JSON
{
  "generatedUtc":     "$(date -u '+%Y-%m-%d %H:%M:%SZ')",
  "subscriptionName": "${SUB_NAME}",
  "subscriptionId":   "${SUB_ID}",
  "resourceGroup":    "${RESOURCE_GROUP}",
  "location":         "${LOCATION}",
  "appServicePlan":   "${PLAN_NAME}",
  "planTier":         "F1 (Free), Linux",
  "dotnetRuntime":    "${DOTNET_RUNTIME}",
  "phpRuntime":       "${PHP_RUNTIME}",
  "csAppName":        "${CS_APP}",
  "csAppUrl":         "https://${CS_APP}.azurewebsites.net",
  "csHealthUrl":      "https://${CS_APP}.azurewebsites.net/health",
  "csKuduUrl":        "https://${CS_APP}.scm.azurewebsites.net",
  "phpAppName":       "${PHP_APP}",
  "phpAppUrl":        "https://${PHP_APP}.azurewebsites.net",
  "phpHealthUrl":     "https://${PHP_APP}.azurewebsites.net/health.php",
  "phpKuduUrl":       "https://${PHP_APP}.scm.azurewebsites.net",
  "appInsightsName":  "${INSIGHTS_NAME}",
  "logAnalyticsName": "${WORKSPACE_NAME}"
}
JSON
ok 'Saved deployment-record.json - paste these URLs into your report'

cat <<SUMMARY

============================================================
 INFRASTRUCTURE READY
============================================================

 C#  app  https://${CS_APP}.azurewebsites.net
 PHP app  https://${PHP_APP}.azurewebsites.net

 Both apps show the Azure placeholder page. They have no code yet.

 NEXT - do these four yourself, they are what the task assesses:

  1. Visual Studio: publish TextToolkit.Web to the EXISTING app
     ${CS_APP}  - do not create a new one.
  2. VS Code: deploy the texttoolkit-php folder to ${PHP_APP}.
  3. Portal > ${INSIGHTS_NAME} > Availability > Add Standard test,
     URL https://${PHP_APP}.azurewebsites.net/health.php
     with a content match on:  "status": "Healthy"
  4. Run  bash 2-verify-deployment.sh  to collect evidence.

 When everything is captured, run  bash 3-teardown.sh
SUMMARY
