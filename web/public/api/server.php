<?php
// Live server status via the SA-MP query protocol ('i' info + 'c' players).
declare(strict_types=1);
require __DIR__ . '/_lib.php';

function wz_query(string $ip, int $port, string $type): ?string
{
    $octets = array_map('intval', explode('.', $ip));
    if (count($octets) !== 4) {
        return null;
    }
    $packet = 'SAMP' . pack('C4', ...$octets) . pack('v', $port) . $type;

    $sock = @stream_socket_client("udp://$ip:$port", $errno, $errstr, 2);
    if (!$sock) {
        return null;
    }
    stream_set_timeout($sock, 2);
    fwrite($sock, $packet);
    $resp = fread($sock, 8192);
    fclose($sock);

    if ($resp === false || strlen($resp) < 11 || $resp[10] !== $type) {
        return null;
    }
    return substr($resp, 11);
}

function wz_parse_info(string $p): ?array
{
    if (strlen($p) < 9) {
        return null;
    }
    $o = 0;
    $password = ord($p[$o]) !== 0; $o += 1;
    $players = unpack('v', substr($p, $o, 2))[1]; $o += 2;
    $max = unpack('v', substr($p, $o, 2))[1]; $o += 2;
    $read = function () use ($p, &$o): string {
        $len = unpack('V', substr($p, $o, 4))[1]; $o += 4;
        $s = substr($p, $o, $len); $o += $len;
        return wz_text(rtrim($s, "\0"));
    };
    $hostname = $read();
    $gamemode = $read();
    $language = $read();
    return [
        'password' => $password,
        'players' => $players,
        'maxPlayers' => $max,
        'hostname' => $hostname,
        'gamemode' => $gamemode,
        'language' => $language,
    ];
}

function wz_parse_players(string $p): array
{
    if (strlen($p) < 2) {
        return [];
    }
    $o = 0;
    $count = unpack('v', substr($p, $o, 2))[1]; $o += 2;
    $out = [];
    for ($i = 0; $i < $count && $o < strlen($p); $i++) {
        $len = ord($p[$o]); $o += 1;
        $name = wz_text(substr($p, $o, $len)); $o += $len;
        $score = unpack('l', substr($p, $o, 4))[1]; $o += 4;
        $out[] = ['name' => $name, 'score' => $score];
    }
    return $out;
}

$status = wz_cached('server', 10, function () {
    $c = wz_config();
    $ip = gethostbyname((string)$c['omp_host']);
    $port = (int)$c['omp_port'];

    $info = wz_query($ip, $port, 'i');
    $parsed = $info !== null ? wz_parse_info($info) : null;
    if ($parsed === null) {
        return ['online' => false, 'info' => null, 'players' => [], 'queriedAt' => time()];
    }
    // The 'c' list is empty above 100 players by protocol; that is fine here.
    $players = wz_query($ip, $port, 'c');
    return [
        'online' => true,
        'info' => $parsed,
        'players' => $players !== null ? wz_parse_players($players) : [],
        'queriedAt' => time(),
    ];
});

wz_json($status, 200, 10);
