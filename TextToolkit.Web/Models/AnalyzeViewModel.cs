using TextToolkit.Web.Services;

namespace TextToolkit.Web.Models;

public class AnalyzeViewModel
{
    public string? InputText { get; set; }
    public int MaxInputLength { get; set; }
    public string EnvironmentLabel { get; set; } = string.Empty;
    public TextAnalysisResult? Result { get; set; }
}
