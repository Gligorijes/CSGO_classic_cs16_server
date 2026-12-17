<?php
declare(strict_types=1);

function cfg(): array {
    static $cfg = null;
    if ($cfg === null) {
        $file = __DIR__ . '/config.php';
        if (!is_file($file)) {
            http_response_code(500);
            echo 'Nedostaje config.php (kopiraj config.sample.php u config.php).';
            exit;
        }
        $cfg = require $file;
    }
    return $cfg;
}

function db(): mysqli {
    static $db = null;
    if ($db === null) {
        $c = cfg();
        mysqli_report(MYSQLI_REPORT_OFF);
        $db = @new mysqli($c['db_host'], $c['db_user'], $c['db_pass'], $c['db_name']);
        if ($db->connect_errno) {
            http_response_code(500);
            echo 'Greska pri konekciji na bazu: ' . h($db->connect_error);
            exit;
        }
        $db->set_charset('utf8mb4');
    }
    return $db;
}

function h($s): string {
    return htmlspecialchars((string)$s, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

function rank_name(int $rank): string {
    $names = [
        'Unranked', 'Silver I', 'Silver II', 'Silver III', 'Silver IV',
        'Silver Elite', 'Silver Elite Master', 'Gold Nova I', 'Gold Nova II',
        'Gold Nova III', 'Gold Nova Master', 'Master Guardian I',
        'Master Guardian II', 'Master Guardian Elite', 'Distinguished Master Guardian',
        'Legendary Eagle', 'Legendary Eagle Master', 'Supreme Master First Class',
        'Global Elite'
    ];
    return $names[$rank] ?? 'Unranked';
}

function mode_name(int $mode): string {
    if ($mode === 2) return 'Retakes';
    if ($mode === 1) return 'DeathMatch';
    return 'Klasika / Mix';
}

function fmt_time(int $ts): string {
    if ($ts <= 0) return '-';
    return date('d.m.Y H:i', $ts);
}

function fmt_duration(int $sec): string {
    if ($sec <= 0) return '-';
    $m = intdiv($sec, 60);
    $s = $sec % 60;
    return sprintf('%d:%02d', $m, $s);
}

function a2s_info(): ?array {
    $c = cfg();
    $host = $c['server_host'];
    $port = (int)$c['server_port'];

    $fp = @stream_socket_client("udp://$host:$port", $errno, $errstr, 1.0);
    if (!$fp) return null;

    stream_set_timeout($fp, 1);
    $payload = "\xFF\xFF\xFF\xFFTSource Engine Query\x00";
    fwrite($fp, $payload);

    $data = @fread($fp, 4096);
    if ($data === false || strlen($data) < 6) {
        fclose($fp);
        return null;
    }

    // Challenge response (0x41): posalji ponovo sa challenge-om
    if (ord($data[4]) === 0x41 && strlen($data) >= 9) {
        $challenge = substr($data, 5, 4);
        fwrite($fp, $payload . $challenge);
        $data = @fread($fp, 4096);
        if ($data === false || strlen($data) < 6) {
            fclose($fp);
            return null;
        }
    }
    fclose($fp);

    $type = ord($data[4]);
    $off = 5;

    $readCString = function() use ($data, &$off): string {
        $start = $off;
        $len = strlen($data);
        while ($off < $len && $data[$off] !== "\x00") $off++;
        $s = substr($data, $start, $off - $start);
        if ($off < $len) $off++;
        return $s;
    };

    if ($type === 0x49) { // Source / ReHLDS A2S_INFO
        if (strlen($data) < 10) return null;
        $off++; // protocol
        $name = $readCString();
        $map = $readCString();
        $folder = $readCString();
        $game = $readCString();
        $off += 2; // app id
        $players = ord($data[$off++] ?? "\x00");
        $maxplayers = ord($data[$off++] ?? "\x00");
        $bots = ord($data[$off++] ?? "\x00");
        return [
            'name' => $name,
            'map' => $map,
            'game' => $game,
            'players' => $players,
            'maxplayers' => $maxplayers,
            'bots' => $bots,
            'online' => true,
        ];
    }

    if ($type === 0x6D) { // stari GoldSrc odgovor
        $address = $readCString();
        $name = $readCString();
        $map = $readCString();
        $folder = $readCString();
        $game = $readCString();
        $players = ord($data[$off++] ?? "\x00");
        $maxplayers = ord($data[$off++] ?? "\x00");
        return [
            'name' => $name,
            'map' => $map,
            'game' => $game,
            'players' => $players,
            'maxplayers' => $maxplayers,
            'bots' => 0,
            'online' => true,
        ];
    }

    return null;
}

function page_header(string $title): void {
    $c = cfg();
    $site = $c['site_title'];
    echo '<!DOCTYPE html><html lang="sr"><head><meta charset="utf-8">';
    echo '<meta name="viewport" content="width=device-width, initial-scale=1">';
    echo '<title>' . h($title) . ' - ' . h($site) . '</title>';
    echo '<link rel="stylesheet" href="style.css"></head><body>';
    echo '<header><div class="wrap">';
    echo '<a class="brand" href="index.php">' . h($site) . '</a>';
    echo '<nav><a href="index.php">Pregled</a><a href="players.php">Igraci</a><a href="matches.php">Mecevi</a></nav>';
    echo '</div></header><main class="wrap">';
}

function page_footer(): void {
    echo '</main><footer><div class="wrap">CS:GO Remake 1.6 &middot; ReHLDS / AMXX 1.10 &middot; <span id="refresh-note">podaci uzivo iz baze</span></div></footer></body></html>';
}

function fetch_one(mysqli $db, string $sql, string $types = '', array $params = []): ?array {
    $stmt = $db->prepare($sql);
    if (!$stmt) return null;
    if ($types !== '') $stmt->bind_param($types, ...$params);
    if (!$stmt->execute()) return null;
    $res = $stmt->get_result();
    $row = $res ? $res->fetch_assoc() : null;
    $stmt->close();
    return $row ?: null;
}

function fetch_all(mysqli $db, string $sql, string $types = '', array $params = []): array {
    $stmt = $db->prepare($sql);
    if (!$stmt) return [];
    if ($types !== '') $stmt->bind_param($types, ...$params);
    if (!$stmt->execute()) return [];
    $res = $stmt->get_result();
    $rows = [];
    if ($res) {
        while ($r = $res->fetch_assoc()) $rows[] = $r;
    }
    $stmt->close();
    return $rows;
}
