<?php
// Player profile: /api/player.php?name=<nick>
declare(strict_types=1);
require __DIR__ . '/_lib.php';

const WEAPONS = [
    0 => 'Puños', 1 => 'Manopla', 2 => 'Palo de golf', 3 => 'Porra', 4 => 'Cuchillo', 5 => 'Bate',
    6 => 'Pala', 7 => 'Taco de pool', 8 => 'Katana', 9 => 'Motosierra', 14 => 'Flores', 15 => 'Bastón',
    16 => 'Granada', 17 => 'Gas lacrimógeno', 18 => 'Molotov', 22 => '9mm', 23 => '9mm con silenciador',
    24 => 'Desert Eagle', 25 => 'Escopeta', 26 => 'Recortada', 27 => 'Escopeta de combate', 28 => 'Micro Uzi',
    29 => 'MP5', 30 => 'AK-47', 31 => 'M4', 32 => 'Tec-9', 33 => 'Rifle', 34 => 'Francotirador',
    35 => 'RPG', 36 => 'Lanzacohetes guiado', 37 => 'Lanzallamas', 38 => 'Minigun', 39 => 'C4',
    41 => 'Spray', 42 => 'Extintor', 43 => 'Cámara', 46 => 'Paracaídas',
    49 => 'Atropello', 50 => 'Hélices', 51 => 'Explosión', 53 => 'Ahogado', 54 => 'Caída',
];

$name = trim((string)($_GET['name'] ?? ''));
if ($name === '' || strlen($name) > 64) {
    wz_json(['error' => 'not found'], 404);
}

try {
    $db = wz_db();
    $st = $db->prepare(
        'SELECT u.id, u.name, u.kills, u.deaths, u.captures, u.score, u.money, u.playtime,
                u.equipped_banner, c.name AS clan_name
         FROM users u LEFT JOIN clans c ON c.id = u.clan_id
         WHERE u.name = ? LIMIT 1'
    );
    $st->execute([$name]);
    $u = $st->fetch();
    if (!$u) {
        wz_json(['error' => 'not found'], 404);
    }

    $w = $db->prepare('SELECT weapon, COUNT(*) AS cnt FROM kills WHERE killer_id = ? GROUP BY weapon ORDER BY cnt DESC LIMIT 8');
    $w->execute([(int)$u['id']]);
    $weapons = array_map(fn($r) => [
        'weapon' => (int)$r['weapon'],
        'name' => WEAPONS[(int)$r['weapon']] ?? ('Arma ' . (int)$r['weapon']),
        'kills' => (int)$r['cnt'],
    ], $w->fetchAll());

    $banner = preg_replace('/[^a-zA-Z0-9_-]/', '', (string)($u['equipped_banner'] ?? '')) ?: 'warzone';

    wz_json([
        'name' => wz_text($u['name']),
        'kills' => (int)$u['kills'],
        'deaths' => (int)$u['deaths'],
        'captures' => (int)$u['captures'],
        'score' => (int)$u['score'],
        'money' => (int)$u['money'],
        'playtime' => (int)$u['playtime'],
        'banner' => $banner,
        'clanName' => $u['clan_name'] !== null ? wz_text($u['clan_name']) : null,
        'weapons' => $weapons,
    ], 200, 30);
} catch (Throwable $e) {
    error_log('[wz-web] player: ' . $e->getMessage());
    wz_json(['error' => 'database unavailable'], 503);
}
