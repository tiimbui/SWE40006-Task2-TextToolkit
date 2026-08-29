# TextToolkit — SWE40006 Deployment Portfolio Task 2

Two web applications, one analysis engine, two runtimes, deployed to Azure App Service.

    TextToolkit.Web/      ASP.NET Core 8 MVC   published from Visual Studio
    texttoolkit-php/      PHP 8.x              deployed from VS Code
    scripts/              Azure CLI provisioning, verification and teardown

TextToolkit reports character, word, sentence and paragraph counts plus an
estimated reading time. It is a web port of the desktop application packaged
for Deployment Portfolio Task 1.

Both implementations run the same algorithm, including tie-breaking rules.
Given identical input they return identical output, so any difference observed between the two deployments is
attributable to hosting and configuration rather than to the applications.

## Architecture

One resource group holds one Linux App Service Plan (Free F1) shared by both
web apps, plus an Application Insights component backed by a Log Analytics
workspace. Linux was chosen because PHP is supported only on App Service for
Linux, so a single plan can host both runtimes.

## Configuration

Neither application holds environment-specific values in source. Both read the
same three logical settings, under each runtime's own naming convention:

| Meaning              | C# App Setting                | PHP App Setting               | Default |
|----------------------|-------------------------------|-------------------------------|---------|
| Max input characters | `TextToolkit__MaxInputLength` | `TEXTTOOLKIT_MAX_INPUT_LENGTH`| 5000    |
| Reading speed (wpm)  | `TextToolkit__WordsPerMinute` | `TEXTTOOLKIT_WORDS_PER_MINUTE`| 238     |
| Environment label    | `TextToolkit__EnvironmentLabel`| `TEXTTOOLKIT_ENVIRONMENT_LABEL`| Local development |

The C# keys use a **double** underscore: ASP.NET Core treats it as the section
separator when mapping a flat environment variable onto nested configuration.
PHP reads `getenv()` directly, so it uses conventional upper snake case.
Both are matched case-sensitively on Linux App Service.

## Health endpoints

    C#    GET /health       200 "Healthy"  |  503 "Unhealthy"
    PHP   GET /health.php   200 JSON       |  503 JSON with problems[]

Each endpoint checks configuration as well as liveness, so a running but
misconfigured application reports unhealthy. Setting `MaxInputLength` to 0
is enough to make either probe fail.

## Running locally

    cd TextToolkit.Web && dotnet run
    cd texttoolkit-php && php -S localhost:8080

## Deploying

    cd scripts
    az login
    ./1-deploy-infrastructure.ps1      # or: bash 1-deploy-infrastructure.sh

Then publish `TextToolkit.Web` from Visual Studio and deploy `texttoolkit-php`
from VS Code, both to the **existing** apps the script created. Verify with
`2-verify-deployment.ps1` and remove everything with `3-teardown.ps1`.

## A note on reading settings in PHP

`getenv('KEY') ?: $default` is unsafe for numeric settings. `getenv()` returns
the string `"0"` for a zero value, `"0"` is falsy in PHP, and the expression
silently substitutes the default — which would stop the health check ever
detecting the misconfiguration it exists to detect. `lib/analyzer.php` uses a
`tt_env()` helper that compares against `false` explicitly.

## Licence

MIT — see LICENSE.
