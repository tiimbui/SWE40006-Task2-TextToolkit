<#
    SWE40006 Deployment Portfolio Task 2
    Script 1 of 3 - Provision all Azure infrastructure

    Creates, in one resource group:
      * a Linux App Service Plan on the Free F1 tier
      * a web app for the C# application  (.NET)
      * a web app for the PHP application (PHP 8.x)
      * App Settings for both, using each runtime's own naming convention
      * a health check path on each app
      * a Log Analytics workspace and an Application Insights component
      * Application Insights auto-instrumentation settings on the C# app

    It does NOT deploy code. You publish the C# app from Visual Studio and the
    PHP app from VS Code, because those IDE steps are what the task assesses.

    Prerequisites: Azure CLI installed, and 'az login' completed.
    Run from PowerShell:  .\1-deploy-infrastructure.ps1
#>

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------- settings --
$ResourceGroup = 'SWE40006-Task2'
$Location      = 'australiaeast'
$PlanName      = 'swe40006-plan'
$WorkspaceName = 'swe40006-logs'
$InsightsName  = 'texttoolkit-insights'

# App names must be globally unique. Change the suffix if creation fails.
$Suffix        = (Get-Random -Minimum 10000 -Maximum 99999)
$CsAppName     = "texttoolkit-cs-$Suffix"
$PhpAppName    = "texttoolkit-php-$Suffix"

function Step($n, $text) { Write-Host "`n[$n] $text" -ForegroundColor Cyan }
function Ok($text)       { Write-Host "    OK  $text" -ForegroundColor Green }

# ------------------------------------------------------------- preflight ----
Step 0 'Checking prerequisites'

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw "Azure CLI not found. Install it from https://aka.ms/installazurecliwindows, then run 'az login'."
}

$account = az account show -o json 2>$null | ConvertFrom-Json
if (-not $account) { throw "Not signed in. Run 'az login' first, then re-run this script." }

# --- Choose the right subscription -------------------------------------------
# A student account often sees more than one subscription: their own, plus one
# or more the university administers. Deploying into a university-administered
# subscription fails on policy or RBAC, usually with a confusing error, so pick
# deliberately rather than accepting whatever the CLI defaults to.
$subs = az account list --all -o json 2>$null | ConvertFrom-Json
if ($subs.Count -gt 1) {
    Write-Host "    Subscriptions visible to this account:"
    $i = 0
    foreach ($sub in $subs) {
        $mark = if ($sub.id -eq $account.id) { '*' } else { ' ' }
        Write-Host ("      [{0}]{1} {2}" -f $i, $mark, $sub.name)
        $i++
    }

    $student = $subs | Where-Object { $_.name -match '(?i)student' } | Select-Object -First 1
    if ($student -and $student.id -ne $account.id) {
        Write-Host "    Switching to '$($student.name)' - your own subscription." -ForegroundColor Yellow
        az account set --subscription $student.id | Out-Null
        $account = az account show -o json | ConvertFrom-Json
    }
    elseif (-not $student) {
        Write-Host "    No subscription with 'Student' in the name was found." -ForegroundColor Yellow
        Write-Host "    Deploying into a university-administered subscription will fail." -ForegroundColor Yellow
        $pick = Read-Host "    Enter the number of the subscription to use, or press Enter to keep the one marked *"
        if ($pick -match '^\d+$' -and [int]$pick -lt $subs.Count) {
            az account set --subscription $subs[[int]$pick].id | Out-Null
            $account = az account show -o json | ConvertFrom-Json
        }
    }
}

Ok "Subscription: $($account.name)"
Ok "Subscription id: $($account.id)"
Ok "Signed in as : $($account.user.name)"

if ($account.name -notmatch '(?i)student|free|pay-as-you-go') {
    Write-Host "    WARNING  '$($account.name)' does not look like a personal subscription." -ForegroundColor Yellow
    $go = Read-Host "    Continue anyway? (y/N)"
    if ($go -ne 'y') { throw 'Cancelled. Run: az account set --subscription <name>   then try again.' }
}

# Record subscription details for the report's environment table.
$account | ConvertTo-Json -Depth 4 | Out-File -Encoding utf8 'evidence-subscription.json'

az config set extension.use_dynamic_install=yes_without_prompt --only-show-errors 2>$null | Out-Null

# Discover the runtime strings rather than hard-coding versions that may have
# been retired. The list is newest-first for each stack.
Step 1 'Discovering available Linux runtimes'
$runtimes = az webapp list-runtimes --os-type linux -o tsv

$DotnetRuntime = $runtimes | Where-Object { $_ -eq 'DOTNETCORE:8.0' } | Select-Object -First 1
if (-not $DotnetRuntime) {
    $DotnetRuntime = $runtimes | Where-Object { $_ -like 'DOTNETCORE:*' } | Select-Object -First 1
}
$PhpRuntime = $runtimes | Where-Object { $_ -like 'PHP:8*' } | Select-Object -First 1
if (-not $PhpRuntime) { $PhpRuntime = $runtimes | Where-Object { $_ -like 'PHP:*' } | Select-Object -First 1 }

if (-not $DotnetRuntime) { throw 'No .NET runtime available on Linux App Service.' }
if (-not $PhpRuntime)    { throw 'No PHP runtime available on Linux App Service.' }
Ok ".NET runtime : $DotnetRuntime"
Ok "PHP runtime  : $PhpRuntime"

if ($DotnetRuntime -ne 'DOTNETCORE:8.0') {
    Write-Host "    NOTE  .NET 8 was not offered. Retarget your project to match $DotnetRuntime," -ForegroundColor Yellow
    Write-Host "          or a 500.30 start-up failure is likely." -ForegroundColor Yellow
}

# ------------------------------------------------------------ resources -----
Step 2 "Creating resource group '$ResourceGroup' in $Location"
az group create --name $ResourceGroup --location $Location --only-show-errors | Out-Null
Ok 'Resource group ready'

Step 3 "Creating Linux App Service Plan '$PlanName' on the Free F1 tier"
az appservice plan create `
    --name $PlanName --resource-group $ResourceGroup `
    --location $Location --is-linux --sku F1 --only-show-errors | Out-Null
Ok 'Plan created. One plan will host both applications.'

Step 4 "Creating web app '$CsAppName' ($DotnetRuntime)"
az webapp create `
    --name $CsAppName --resource-group $ResourceGroup --plan $PlanName `
    --runtime $DotnetRuntime --only-show-errors | Out-Null
Ok "https://$CsAppName.azurewebsites.net"

Step 5 "Creating web app '$PhpAppName' ($PhpRuntime)"
az webapp create `
    --name $PhpAppName --resource-group $ResourceGroup --plan $PlanName `
    --runtime $PhpRuntime --only-show-errors | Out-Null
Ok "https://$PhpAppName.azurewebsites.net"

# --------------------------------------------------------- app settings -----
# The two runtimes read the same three logical settings under different names.
# ASP.NET Core needs a DOUBLE underscore because it maps a flat environment
# variable onto a nested configuration section. PHP reads getenv() directly,
# so it uses conventional upper snake case.

Step 6 'Applying App Settings to the C# app'
az webapp config appsettings set `
    --name $CsAppName --resource-group $ResourceGroup --only-show-errors `
    --settings `
        'TextToolkit__MaxInputLength=1200' `
        'TextToolkit__WordsPerMinute=238' `
        'TextToolkit__EnvironmentLabel=Azure App Service (Linux) - C#' | Out-Null
Ok 'MaxInputLength deliberately set to 1200, not the file default of 5000,'
Ok 'so the override is visible on the rendered page.'

Step 7 'Applying App Settings to the PHP app'
az webapp config appsettings set `
    --name $PhpAppName --resource-group $ResourceGroup --only-show-errors `
    --settings `
        'TEXTTOOLKIT_MAX_INPUT_LENGTH=1200' `
        'TEXTTOOLKIT_WORDS_PER_MINUTE=238' `
        'TEXTTOOLKIT_ENVIRONMENT_LABEL=Azure App Service (Linux) - PHP' | Out-Null
Ok 'Same three settings, PHP naming convention'

# -------------------------------------------------------- health checks -----
# There is no dedicated --health-check-path flag; the site config property is
# set through --generic-configurations.
Step 8 'Enabling health check probes'
# The az help warns that PowerShell mangles escaped JSON here, so the
# key=value form is used instead - no quoting problems.
az webapp config set --name $CsAppName --resource-group $ResourceGroup `
    --generic-configurations 'healthCheckPath=/health' --only-show-errors | Out-Null
Ok "C#  probe -> /health"
az webapp config set --name $PhpAppName --resource-group $ResourceGroup `
    --generic-configurations 'healthCheckPath=/health.php' --only-show-errors | Out-Null
Ok "PHP probe -> /health.php"

# ------------------------------------------------------------- logging ------
Step 9 'Enabling application and web server logging'
az webapp log config --name $CsAppName --resource-group $ResourceGroup `
    --application-logging filesystem --level information `
    --web-server-logging filesystem --only-show-errors | Out-Null
az webapp log config --name $PhpAppName --resource-group $ResourceGroup `
    --web-server-logging filesystem --only-show-errors | Out-Null
Ok 'Filesystem application logging switches itself off after 12 hours.'
Ok 'Capture your log stream evidence in the same sitting.'

# --------------------------------------------------- application insights ---
Step 10 "Creating Log Analytics workspace '$WorkspaceName'"
az monitor log-analytics workspace create `
    --workspace-name $WorkspaceName --resource-group $ResourceGroup `
    --location $Location --only-show-errors | Out-Null
$workspaceId = az monitor log-analytics workspace show `
    --workspace-name $WorkspaceName --resource-group $ResourceGroup --query id -o tsv
Ok 'Workspace ready'

Step 11 "Creating Application Insights component '$InsightsName'"
az monitor app-insights component create `
    --app $InsightsName --resource-group $ResourceGroup --location $Location `
    --application-type web --kind web --workspace $workspaceId --only-show-errors | Out-Null
$connectionString = az monitor app-insights component show `
    --app $InsightsName --resource-group $ResourceGroup --query connectionString -o tsv
Ok 'Component created'

Step 12 'Attaching auto-instrumentation to the C# app'
# All four settings are required on Linux. The agent version is ~3 on Linux
# (Windows uses ~2). PHP is deliberately absent here: auto-instrumentation
# supports .NET, Java, Node.js and Python only, so the PHP app is monitored
# by an availability test instead - see the manual step printed below.
az webapp config appsettings set `
    --name $CsAppName --resource-group $ResourceGroup --only-show-errors `
    --settings `
        "APPLICATIONINSIGHTS_CONNECTION_STRING=$connectionString" `
        'ApplicationInsightsAgent_EXTENSION_VERSION=~3' `
        'XDT_MicrosoftApplicationInsights_Mode=recommended' `
        'XDT_MicrosoftApplicationInsights_PreemptSdk=1' | Out-Null
Ok 'Agent attached with no code change and no added package'

# ------------------------------------------------------------- summary ------
Step 13 'Writing deployment record'

$record = [ordered]@{
    generatedUtc      = (Get-Date).ToUniversalTime().ToString('u')
    subscriptionName  = $account.name
    subscriptionId    = $account.id
    resourceGroup     = $ResourceGroup
    location          = $Location
    appServicePlan    = $PlanName
    planTier          = 'F1 (Free), Linux'
    dotnetRuntime     = $DotnetRuntime
    phpRuntime        = $PhpRuntime
    csAppName         = $CsAppName
    csAppUrl          = "https://$CsAppName.azurewebsites.net"
    csHealthUrl       = "https://$CsAppName.azurewebsites.net/health"
    csKuduUrl         = "https://$CsAppName.scm.azurewebsites.net"
    phpAppName        = $PhpAppName
    phpAppUrl         = "https://$PhpAppName.azurewebsites.net"
    phpHealthUrl      = "https://$PhpAppName.azurewebsites.net/health.php"
    phpKuduUrl        = "https://$PhpAppName.scm.azurewebsites.net"
    appInsightsName   = $InsightsName
    logAnalyticsName  = $WorkspaceName
}
$record | ConvertTo-Json -Depth 3 | Out-File -Encoding utf8 'deployment-record.json'
Ok 'Saved deployment-record.json - paste these URLs into your report'

Write-Host "`n============================================================" -ForegroundColor Cyan
Write-Host " INFRASTRUCTURE READY" -ForegroundColor Cyan
Write-Host "============================================================`n" -ForegroundColor Cyan
Write-Host " C#  app  $($record.csAppUrl)"
Write-Host " PHP app  $($record.phpAppUrl)`n"
Write-Host " Both apps currently show the Azure placeholder page." -ForegroundColor Yellow
Write-Host " They have no code yet. That is expected.`n" -ForegroundColor Yellow

Write-Host " NEXT - do these four things yourself, they are what the task assesses:`n" -ForegroundColor White
Write-Host "  1. Visual Studio: open TextToolkit.Web, right-click Publish, target"
Write-Host "     Azure App Service (Linux), and SELECT THE EXISTING app"
Write-Host "     $($record.csAppName)  - do not create a new one."
Write-Host "  2. VS Code: open the texttoolkit-php folder, Azure panel, right-click"
Write-Host "     $($record.phpAppName)  and choose Deploy to Web App."
Write-Host "  3. Portal > $InsightsName > Availability > Add Standard test,"
Write-Host "     URL $($record.phpHealthUrl)"
Write-Host '     with a content match on:  "status": "Healthy"'
Write-Host "     (This is how the PHP app gets into Application Insights, because"
Write-Host "      auto-instrumentation does not support PHP.)"
Write-Host "  4. Run .\2-verify-deployment.ps1 to collect your evidence.`n"
Write-Host " When everything is captured, run .\3-teardown.ps1`n" -ForegroundColor Yellow
