<?php
// Shared helpers for the site API. Config lives OUTSIDE the web root:
//   /etc/wz-web/config.php   (or the path in the WZ_WEB_CONFIG env var)
// returning an array with db_* keys, omp_host/omp_port and odi_image_dir.
declare(strict_types=1);

if (basename($_SERVER['SCRIPT_FILENAME'] ?? '') === '_lib.php') {
    http_response_code(404);
    exit;
}

function wz_config(): array
{
    static $cfg = null;
    if ($cfg === null) {
        $path = getenv('WZ_WEB_CONFIG') ?: '/etc/wz-web/config.php';
        $cfg = is_readable($path) ? (require $path) : [];
        $cfg += [
            'db_host' => '127.0.0.1',
            'db_port' => 3306,
            'db_name' => 'wz_db',
            'db_user' => 'wzweb',
            'db_pass' => '',
            'omp_host' => '127.0.0.1',
            'omp_port' => 7777,
            'odi_image_dir' => '/var/lib/wz-web/odi-images',
        ];
    }
    return $cfg;
}

function wz_db(): PDO
{
    static $pdo = null;
    if ($pdo === null) {
        $c = wz_config();
        $dsn = sprintf('mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4', $c['db_host'], $c['db_port'], $c['db_name']);
        $pdo = new PDO($dsn, $c['db_user'], $c['db_pass'], [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
            PDO::ATTR_TIMEOUT => 3,
        ]);
    }
    return $pdo;
}

function wz_json($data, int $status = 200, int $maxAge = 0): void
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    header('X-Content-Type-Options: nosniff');
    header($maxAge > 0 ? "Cache-Control: public, max-age=$maxAge" : 'Cache-Control: no-store');
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
    exit;
}

/** Tiny file cache so a burst of visitors does not hammer MySQL or the game server. */
function wz_cached(string $key, int $ttl, callable $produce)
{
    $file = sys_get_temp_dir() . '/wzweb-' . preg_replace('/[^a-z0-9_-]/i', '_', $key) . '.json';
    if (is_file($file) && (time() - filemtime($file)) < $ttl) {
        $raw = file_get_contents($file);
        if ($raw !== false) {
            return json_decode($raw, true);
        }
    }
    $value = $produce();
    @file_put_contents($file, json_encode($value), LOCK_EX);
    return $value;
}

/** Game strings come from the SA-MP client in Windows-1252. */
function wz_text(?string $s): string
{
    if ($s === null) {
        return '';
    }
    // No mbstring on the EC2: preg //u validates UTF-8, iconv converts.
    if (preg_match('//u', $s) === 1) {
        return $s;
    }
    $out = @iconv('Windows-1252', 'UTF-8//IGNORE', $s);
    return $out === false ? '' : $out;
}
