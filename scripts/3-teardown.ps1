<#
    SWE40006 Deployment Portfolio Task 2
    Script 3 of 3 - Remove all Azure resources

    RUN THIS ONLY AFTER every screenshot is saved and your report records the
    public URLs as text. Deleting the resource group makes those URLs dead.

    If you would rather keep the URLs resolvable until your result is released,
    choose option 2 when prompted - stopped apps on a Free F1 plan cost nothing.
#>

$ErrorActionPreference = 'Stop'

if (-not (Test-Path 'deployment-record.json')) { throw 'deployment-record.json not found.' }
$d = Get-Content 'deployment-record.json' -Raw | ConvertFrom-Json

Write-Host "`nResource group: $($d.resourceGroup)" -ForegroundColor Cyan
Write-Host "  C#  $($d.csAppUrl)"
Write-Host "  PHP $($d.phpAppUrl)`n"

Write-Host 'Choose:' -ForegroundColor White
Write-Host '  1  Stop both apps    - keeps the resources and the URLs, costs nothing on F1'
Write-Host '  2  Delete everything - removes the resource group permanently'
Write-Host '  3  Cancel'
$choice = Read-Host "`nEnter 1, 2 or 3"

switch ($choice) {
    '1' {
        az webapp stop --name $d.csAppName  --resource-group $d.resourceGroup --only-show-errors | Out-Null
        az webapp stop --name $d.phpAppName --resource-group $d.resourceGroup --only-show-errors | Out-Null
        Write-Host "`nBoth apps stopped. They now return HTTP 403 'web app is stopped'." -ForegroundColor Green
        Write-Host 'Screenshot that page - it is the Credit-level deactivation evidence.' -ForegroundColor Green
        Write-Host "Restart later with:  az webapp start --name $($d.csAppName) --resource-group $($d.resourceGroup)"
    }
    '2' {
        Write-Host "`nThis permanently deletes $($d.resourceGroup) and everything in it." -ForegroundColor Yellow
        $confirm = Read-Host "Type the resource group name to confirm"
        if ($confirm -ne $d.resourceGroup) { Write-Host 'Name did not match. Nothing deleted.' -ForegroundColor Red; exit }
        az group delete --name $d.resourceGroup --yes --no-wait --only-show-errors
        Write-Host "`nDeletion started. It runs in the background and takes a few minutes." -ForegroundColor Green
        Write-Host 'Check with:  az group list -o table' -ForegroundColor Green
    }
    default { Write-Host "`nCancelled. Nothing changed." }
}
