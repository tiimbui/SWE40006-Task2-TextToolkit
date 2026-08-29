<?php
declare(strict_types=1);
require_once __DIR__ . '/lib/analyzer.php';

$config = tt_config();
$input  = '';
$result = null;
$error  = null;

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $input = (string)($_POST['inputText'] ?? '');
    if (trim($input) === '') {
        $error = 'Enter some text to analyse.';
    } else {
        try {
            $result = tt_analyze($input, $config);
            // Writes to the PHP error log (stderr), which Azure App Service Linux
            // captures and surfaces in the live log stream.
            error_log(sprintf('Analysed %d characters into %d words.',
                $result['characters'], $result['words']));
        } catch (InvalidArgumentException $e) {
            $error = $e->getMessage();
            error_log('Analyse rejected: ' . $e->getMessage());
        }
    }
}

function e(string $v): string { return htmlspecialchars($v, ENT_QUOTES, 'UTF-8'); }
?>
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>TextToolkit PHP</title>
<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css">
</head>
<body class="bg-light">
<div class="container py-4">
  <div class="row"><div class="col-lg-8">
    <h1 class="display-6">TextToolkit <span class="badge bg-secondary align-middle">PHP</span></h1>
    <p class="text-muted">
      Same analysis engine as the C# app, running on PHP <?= e(PHP_VERSION) ?>.
      Limit: <?= (int)$config['maxInputLength'] ?> characters
      (App Setting <code>TEXTTOOLKIT_MAX_INPUT_LENGTH</code>).
    </p>

    <?php if ($error !== null): ?>
      <div class="alert alert-warning"><?= e($error) ?></div>
    <?php endif; ?>

    <form method="post">
      <div class="mb-3">
        <label class="form-label" for="inputText">Text to analyse</label>
        <textarea id="inputText" name="inputText" class="form-control" rows="10"><?= e($input) ?></textarea>
      </div>
      <button type="submit" class="btn btn-primary">Analyse</button>
    </form>

    <?php if ($result !== null): ?>
      <h2 class="h4 mt-4">Results</h2>
      <table class="table table-sm table-striped bg-white">
        <tbody>
          <tr><th scope="row">Characters</th><td><?= $result['characters'] ?></td></tr>
          <tr><th scope="row">Characters (no spaces)</th><td><?= $result['charactersNoSpaces'] ?></td></tr>
          <tr><th scope="row">Words</th><td><?= $result['words'] ?></td></tr>
          <tr><th scope="row">Sentences</th><td><?= $result['sentences'] ?></td></tr>
          <tr><th scope="row">Paragraphs</th><td><?= $result['paragraphs'] ?></td></tr>
          <tr><th scope="row">Estimated reading time</th><td><?= $result['readingMinutes'] ?> minutes</td></tr>
          <tr><th scope="row">Longest word</th><td><?= e($result['longestWord']) ?></td></tr>
        </tbody>
      </table>
      <?php if (!empty($result['topWords'])): ?>
        <h3 class="h6">Most frequent words (4+ letters)</h3>
        <ul>
          <?php foreach ($result['topWords'] as $word => $count): ?>
            <li><?= e((string)$word) ?> &mdash; <?= (int)$count ?></li>
          <?php endforeach; ?>
        </ul>
      <?php endif; ?>
    <?php endif; ?>

    <hr>
    <p class="small text-muted">
      Served by: <strong><?= e($config['environmentLabel']) ?></strong> &middot;
      PHP <?= e(PHP_VERSION) ?> on <?= e(PHP_OS_FAMILY) ?> &middot;
      <a href="health.php">health.php</a>
    </p>
  </div></div>
</div>
</body>
</html>
