using Microsoft.Extensions.Diagnostics.HealthChecks;
using Microsoft.Extensions.Options;

namespace TextToolkit.Web.Services;

/// <summary>
/// Fails the /health probe when required settings are missing or nonsensical.
/// This is what turns the health endpoint from "the process is alive" into
/// "the process is actually configured correctly".
/// </summary>
public class ConfigurationHealthCheck : IHealthCheck
{
    private readonly TextToolkitOptions _options;

    public ConfigurationHealthCheck(IOptions<TextToolkitOptions> options) => _options = options.Value;

    public Task<HealthCheckResult> CheckHealthAsync(
        HealthCheckContext context,
        CancellationToken cancellationToken = default)
    {
        var problems = new List<string>();

        if (_options.MaxInputLength <= 0)
            problems.Add("TextToolkit__MaxInputLength must be greater than zero.");

        if (_options.WordsPerMinute <= 0)
            problems.Add("TextToolkit__WordsPerMinute must be greater than zero.");

        if (string.IsNullOrWhiteSpace(_options.EnvironmentLabel))
            problems.Add("TextToolkit__EnvironmentLabel is not set.");

        var result = problems.Count == 0
            ? HealthCheckResult.Healthy($"Configuration loaded for '{_options.EnvironmentLabel}'.")
            : HealthCheckResult.Unhealthy(string.Join(" ", problems));

        return Task.FromResult(result);
    }
}
