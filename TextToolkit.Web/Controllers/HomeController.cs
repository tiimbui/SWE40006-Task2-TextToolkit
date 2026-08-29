using System.Diagnostics;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Options;
using TextToolkit.Web.Models;
using TextToolkit.Web.Services;

namespace TextToolkit.Web.Controllers;

public class HomeController : Controller
{
    private readonly ITextAnalyzer _analyzer;
    private readonly TextToolkitOptions _options;
    private readonly ILogger<HomeController> _logger;

    public HomeController(
        ITextAnalyzer analyzer,
        IOptions<TextToolkitOptions> options,
        ILogger<HomeController> logger)
    {
        _analyzer = analyzer;
        _options = options.Value;
        _logger = logger;
    }

    [HttpGet]
    public IActionResult Index()
    {
        // Written at Information level so it appears in the Azure live log stream.
        _logger.LogInformation(
            "Index requested. Environment={Environment} MaxInputLength={MaxInputLength}",
            _options.EnvironmentLabel, _options.MaxInputLength);

        return View(new AnalyzeViewModel
        {
            MaxInputLength = _options.MaxInputLength,
            EnvironmentLabel = _options.EnvironmentLabel
        });
    }

    [HttpPost]
    [ValidateAntiForgeryToken]
    public IActionResult Index(AnalyzeViewModel model)
    {
        model.MaxInputLength = _options.MaxInputLength;
        model.EnvironmentLabel = _options.EnvironmentLabel;

        if (string.IsNullOrWhiteSpace(model.InputText))
        {
            ModelState.AddModelError(nameof(model.InputText), "Enter some text to analyse.");
            _logger.LogWarning("Analyse rejected: empty input.");
            return View(model);
        }

        try
        {
            var sw = Stopwatch.StartNew();
            model.Result = _analyzer.Analyze(model.InputText);
            sw.Stop();

            _logger.LogInformation(
                "Analysed {Characters} characters into {Words} words in {ElapsedMs} ms.",
                model.Result.Characters, model.Result.Words, sw.ElapsedMilliseconds);
        }
        catch (ArgumentOutOfRangeException ex)
        {
            ModelState.AddModelError(nameof(model.InputText), ex.Message);
            _logger.LogWarning(ex, "Analyse rejected: input exceeded the configured maximum.");
        }

        return View(model);
    }

    [ResponseCache(Duration = 0, Location = ResponseCacheLocation.None, NoStore = true)]
    public IActionResult Error() =>
        View(new ErrorViewModel { RequestId = Activity.Current?.Id ?? HttpContext.TraceIdentifier });
}
