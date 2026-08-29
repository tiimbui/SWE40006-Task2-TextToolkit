using System.Globalization;
using System.Text.RegularExpressions;
using Microsoft.Extensions.Options;

namespace TextToolkit.Web.Services;

public record TextAnalysisResult(
    int Characters,
    int CharactersNoSpaces,
    int Words,
    int Sentences,
    int Paragraphs,
    double ReadingMinutes,
    string LongestWord,
    IReadOnlyList<KeyValuePair<string, int>> TopWords);

public interface ITextAnalyzer
{
    TextAnalysisResult Analyze(string input);
}

public class TextAnalyzer : ITextAnalyzer
{
    private static readonly Regex WordPattern =
        new(@"[\p{L}\p{Nd}][\p{L}\p{Nd}'\-]*", RegexOptions.Compiled);

    private static readonly Regex SentencePattern =
        new(@"[^.!?]*[.!?]+", RegexOptions.Compiled);

    private readonly TextToolkitOptions _options;

    public TextAnalyzer(IOptions<TextToolkitOptions> options) => _options = options.Value;

    public TextAnalysisResult Analyze(string input)
    {
        input ??= string.Empty;

        if (input.Length > _options.MaxInputLength)
        {
            throw new ArgumentOutOfRangeException(
                nameof(input),
                $"Input is {input.Length} characters; the configured maximum is {_options.MaxInputLength}.");
        }

        var words = WordPattern.Matches(input).Select(m => m.Value).ToList();

        var sentences = SentencePattern.Matches(input).Count;
        // Text with no terminating punctuation is still one sentence if it contains words.
        if (sentences == 0 && words.Count > 0) sentences = 1;

        var paragraphs = input
            .Split(new[] { "\r\n\r\n", "\n\n" }, StringSplitOptions.RemoveEmptyEntries)
            .Count(p => !string.IsNullOrWhiteSpace(p));

        var readingMinutes = _options.WordsPerMinute > 0
            ? Math.Round((double)words.Count / _options.WordsPerMinute, 2)
            : 0d;

        var longest = words
            .OrderByDescending(w => w.Length)
            .ThenBy(w => w, StringComparer.OrdinalIgnoreCase)
            .FirstOrDefault() ?? string.Empty;

        var top = words
            .Select(w => w.ToLower(CultureInfo.InvariantCulture))
            .Where(w => w.Length > 3)
            .GroupBy(w => w)
            .Select(g => new KeyValuePair<string, int>(g.Key, g.Count()))
            .OrderByDescending(kv => kv.Value)
            .ThenBy(kv => kv.Key, StringComparer.Ordinal)
            .Take(5)
            .ToList();

        return new TextAnalysisResult(
            Characters: input.Length,
            CharactersNoSpaces: input.Count(c => !char.IsWhiteSpace(c)),
            Words: words.Count,
            Sentences: sentences,
            Paragraphs: paragraphs,
            ReadingMinutes: readingMinutes,
            LongestWord: longest,
            TopWords: top);
    }
}
