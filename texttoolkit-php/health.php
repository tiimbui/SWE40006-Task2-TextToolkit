<?php
declare(strict_types=1);
require_once __DIR__ . '/lib/analyzer.php';

/**
 * Health probe for the PHP app.
 * Azure App Service "Health check" polls this path and expects HTTP 200-299.
 * Application Insights availability tests also target this URL.
 */

header('Content-Type: application/json');
header('Cache-Control: no-store');

$config   = tt_config();
$problems = [];

if ($config['maxInputLength'] <= 0) {
    $problems[] = 'TEXTTOOLKIT_MAX_INPUT_LENGTH must be greater than zero.';
}
if ($config['wordsPerMinute'] <= 0) {
    $problems[] = 'TEXTTOOLKIT_WORDS_PER_MINUTE must be greater than zero.';
}
if (trim($config['environmentLabel']) === '') {
    $problems[] = 'TEXTTOOLKIT_ENVIRONMENT_LABEL is not set.';
}

// Prove the analysis engine itself still works, not just that PHP is running.
try {
    $probe = tt_analyze('Health probe sentence one. Sentence two.', $config);
    if ($probe['words'] !== 6 || $probe['sentences'] !== 2) {
        $problems[] = 'Self-test returned unexpected counts.';
    }
} catch (Throwable $e) {
    $problems[] = 'Self-test threw: ' . $e->getMessage();
}

$healthy = count($problems) === 0;
http_response_code($healthy ? 200 : 503);

echo json_encode([
    'status'      => $healthy ? 'Healthy' : 'Unhealthy',
    'environment' => $config['environmentLabel'],
    'phpVersion'  => PHP_VERSION,
    'checkedAtUtc'=> gmdate('c'),
    'problems'    => $problems,
], JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES);
