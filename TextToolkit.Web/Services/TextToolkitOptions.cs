namespace TextToolkit.Web.Services;

/// <summary>
/// Strongly-typed settings bound from the "TextToolkit" configuration section.
/// In Azure these are supplied as App Settings (environment variables), NOT from appsettings.json.
/// Azure key names use a double underscore for the section separator, e.g. TextToolkit__MaxInputLength.
/// </summary>
public class TextToolkitOptions
{
    public const string SectionName = "TextToolkit";

    /// <summary>Maximum characters accepted by the analyser. Rejects oversized input early.</summary>
    public int MaxInputLength { get; set; } = 5000;

    /// <summary>Average adult silent reading speed, words per minute. Used for reading-time estimate.</summary>
    public int WordsPerMinute { get; set; } = 238;

    /// <summary>Free-text label shown in the footer so we can prove which environment served the page.</summary>
    public string EnvironmentLabel { get; set; } = "Local";
}
