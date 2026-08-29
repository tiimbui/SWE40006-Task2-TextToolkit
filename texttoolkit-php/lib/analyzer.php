<?php
declare(strict_types=1);

/**
 * TextToolkit analysis engine - PHP port.
 *
 * Deliberately mirrors the algorithm in TextAnalyzer.cs so the two runtimes
 * can be compared side by side. Same input must produce the same numbers.
 */

/**
 * Read one App Setting.
 *
 * Do NOT use `getenv('X') ?: $default` here. getenv() returns the STRING "0"
 * for a setting of zero, and "0" is falsy in PHP, so `?:` would silently
 * replace a deliberate 0 with the default and the health check could never
 * detect the misconfiguration. Compare against false explicitly instead.
 */
function tt_env(string $name, string $default): string
{
    $value = getenv($name);
    return ($value === false || $value === '') ? $default : $value;
}

function tt_config(): array
{
    // Azure App Settings arrive as plain environment variables on Linux App Service.
    // Names are case-sensitive; these must match the Configuration blade exactly.
    return [
        'maxInputLength'   => (int) tt_env('TEXTTOOLKIT_MAX_INPUT_LENGTH', '5000'),
        'wordsPerMinute'   => (int) tt_env('TEXTTOOLKIT_WORDS_PER_MINUTE', '238'),
        'environmentLabel' =>       tt_env('TEXTTOOLKIT_ENVIRONMENT_LABEL', 'Local development'),
    ];
}

/**
 * @throws InvalidArgumentException when the input exceeds the configured maximum.
 */
function tt_analyze(string $input, array $config): array
{
    if (mb_strlen($input) > $config['maxInputLength']) {
        throw new InvalidArgumentException(sprintf(
            'Input is %d characters; the configured maximum is %d.',
            mb_strlen($input),
            $config['maxInputLength']
        ));
    }

    // \p{L} = any letter, \p{Nd} = any decimal digit. /u enables Unicode mode,
    // matching the .NET regex so both apps count non-ASCII words identically.
    preg_match_all("/[\p{L}\p{Nd}][\p{L}\p{Nd}'\-]*/u", $input, $wordMatches);
    $words = $wordMatches[0];
    $wordCount = count($words);

    preg_match_all('/[^.!?]*[.!?]+/u', $input, $sentenceMatches);
    $sentences = count($sentenceMatches[0]);
    if ($sentences === 0 && $wordCount > 0) {
        $sentences = 1;
    }

    $paragraphs = count(array_filter(
        preg_split("/(\r\n){2,}|\n{2,}/", $input) ?: [],
        static fn($p) => trim($p) !== ''
    ));

    $readingMinutes = $config['wordsPerMinute'] > 0
        ? round($wordCount / $config['wordsPerMinute'], 2)
        : 0.0;

    // Match TextAnalyzer.cs exactly: longest word, and where several share the
    // maximum length, the alphabetically first of them (case-insensitive).
    // Taking the first-encountered word instead would make the two runtimes
    // disagree on input such as "zebra apple." - C# returns "apple", a
    // first-wins implementation returns "zebra".
    $longest = '';
    $maxLen  = 0;
    foreach ($words as $w) {
        $len = mb_strlen($w);
        if ($len > $maxLen) { $maxLen = $len; }
    }
    if ($maxLen > 0) {
        $candidates = array_values(array_filter($words, static fn($w) => mb_strlen($w) === $maxLen));
        usort($candidates, static fn($a, $b) => strcasecmp($a, $b) ?: strcmp($a, $b));
        $longest = $candidates[0];
    }

    $freq = [];
    foreach ($words as $w) {
        $lower = mb_strtolower($w);
        if (mb_strlen($lower) > 3) {
            $freq[$lower] = ($freq[$lower] ?? 0) + 1;
        }
    }
    // Sort by count desc, then key asc - same tie-break as the C# version.
    uksort($freq, static function ($a, $b) use ($freq) {
        return [$freq[$b], $a] <=> [$freq[$a], $b];
    });
    $topWords = array_slice($freq, 0, 5, true);

    return [
        'characters'          => mb_strlen($input),
        'charactersNoSpaces'  => mb_strlen(preg_replace('/\s+/u', '', $input) ?? ''),
        'words'               => $wordCount,
        'sentences'           => $sentences,
        'paragraphs'          => $paragraphs,
        'readingMinutes'      => $readingMinutes,
        'longestWord'         => $longest,
        'topWords'            => $topWords,
    ];
}
