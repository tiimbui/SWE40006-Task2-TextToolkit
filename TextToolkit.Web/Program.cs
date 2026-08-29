using Microsoft.Extensions.Diagnostics.HealthChecks;
using TextToolkit.Web.Services;

var builder = WebApplication.CreateBuilder(args);

// --- Configuration -------------------------------------------------------
// Bind the "TextToolkit" section. Locally this comes from appsettings.json.
// On Azure the SAME keys arrive as App Settings / environment variables and
// override the file, because EnvironmentVariables is the last provider added
// by CreateBuilder. Nothing secret is ever committed to source control.
builder.Services.Configure<TextToolkitOptions>(
    builder.Configuration.GetSection(TextToolkitOptions.SectionName));

builder.Services.AddSingleton<ITextAnalyzer, TextAnalyzer>();
builder.Services.AddControllersWithViews();

// --- Health checks -------------------------------------------------------
// "self" proves the process is up. "configuration" proves the app actually
// received its settings, so a misconfigured App Setting fails the probe
// instead of silently serving wrong behaviour.
builder.Services.AddHealthChecks()
    .AddCheck("self", () => HealthCheckResult.Healthy("Process is responding."))
    .AddCheck<ConfigurationHealthCheck>("configuration");

var app = builder.Build();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Home/Error");
    app.UseHsts();
}

app.UseHttpsRedirection();
app.UseStaticFiles();
app.UseRouting();
app.UseAuthorization();

// Azure App Service Health check probes this path anonymously and expects 200-299.
app.MapHealthChecks("/health");

app.MapControllerRoute(
    name: "default",
    pattern: "{controller=Home}/{action=Index}/{id?}");

app.Run();
