<?php
// Lifetime rankings, same categories as /top in game.
declare(strict_types=1);
require __DIR__ . '/_lib.php';

try {
    $tops = wz_cached('tops', 60, function () {
        $db = wz_db();
        $q = fn(string $sql) => array_map(function (array $r) {
            foreach ($r as $k => $v) {
                $r[$k] = $k === 'name' ? wz_text($v) : (int)$v;
            }
            return $r;
        }, $db->query($sql)->fetchAll());

        return [
            'kills' => $q('SELECT name, kills, deaths FROM users ORDER BY kills DESC, deaths ASC LIMIT 10'),
            'captures' => $q('SELECT name, captures FROM users ORDER BY captures DESC LIMIT 10'),
            'score' => $q('SELECT name, score FROM users ORDER BY score DESC LIMIT 10'),
            'money' => $q('SELECT name, money FROM users ORDER BY money DESC LIMIT 10'),
            'playtime' => $q('SELECT name, playtime FROM users ORDER BY playtime DESC LIMIT 10'),
        ];
    });
    wz_json($tops, 200, 60);
} catch (Throwable $e) {
    error_log('[wz-web] tops: ' . $e->getMessage());
    wz_json(['error' => 'database unavailable'], 503);
}
