<?php
// One-use ODI image grants issued by the gamemode (season_odi.pwn).
// Apache maps /api/odi/img/<token> here (see web/deploy/wz-web.conf).
declare(strict_types=1);
require __DIR__ . '/_lib.php';

$uri = (string)parse_url($_SERVER['REQUEST_URI'] ?? '', PHP_URL_PATH);
$token = basename($uri);
if (!preg_match('/^[a-f0-9]{32}$/', $token)) {
    http_response_code(404);
    exit;
}

const MIME = ['png' => 'image/png', 'jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg', 'gif' => 'image/gif', 'webp' => 'image/webp'];

try {
    $db = wz_db();
    // Consume the token atomically: a leaked URL stops working after the first read.
    $up = $db->prepare('UPDATE odi_image_grants SET used = 1 WHERE token = ? AND used = 0 AND expires_at > NOW()');
    $up->execute([$token]);
    if ($up->rowCount() !== 1) {
        http_response_code(404);
        exit;
    }
    $st = $db->prepare('SELECT image FROM odi_image_grants WHERE token = ? LIMIT 1');
    $st->execute([$token]);
    $image = basename((string)($st->fetchColumn() ?: ''));
    $ext = strtolower(pathinfo($image, PATHINFO_EXTENSION));
    if (!preg_match('/^[A-Za-z0-9._-]{1,128}$/', $image) || !isset(MIME[$ext])) {
        http_response_code(404);
        exit;
    }
    $file = rtrim(wz_config()['odi_image_dir'], '/') . '/' . $image;
    if (!is_file($file)) {
        http_response_code(404);
        exit;
    }
    header('Content-Type: ' . MIME[$ext]);
    header('Cache-Control: private, max-age=600');
    header('X-Content-Type-Options: nosniff');
    header('Content-Length: ' . filesize($file));
    readfile($file);
} catch (Throwable $e) {
    error_log('[wz-web] odi-img: ' . $e->getMessage());
    http_response_code(404);
}
