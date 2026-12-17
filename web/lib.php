<?php
declare(strict_types=1);

if (!headers_sent()) {
    header('X-Content-Type-Options: nosniff');
    header('X-Frame-Options: DENY');
    header('Referrer-Policy: same-origin');
}

function clean_utf8(string $s): string {
    if (function_exists('mb_check_encoding') && mb_check_encoding($s, 'UTF-8')) return $s;
    $converted = @iconv('CP1250', 'UTF-8//IGNORE', $s);
    if (is_string($converted) && $converted !== '') return $converted;
    return preg_replace('/[^\x20-\x7E]/', '?', $s) ?? $s;
}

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

function asset(string $path): string {
    $file = __DIR__ . '/' . $path;
    $v = is_file($file) ? (string)filemtime($file) : '1';
    return $path . '?v=' . rawurlencode($v);
}

function bootstrap_session(): void {
    if (session_status() === PHP_SESSION_ACTIVE) return;
    if (headers_sent()) return;
    session_name('csgo_panel_sid');
    session_set_cookie_params([
        'lifetime' => 0,
        'path' => '/',
        'httponly' => true,
        'samesite' => 'Lax',
        'secure' => (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off'),
    ]);
    @session_start();
}

function admin_logged_in(): bool {
    if (session_status() !== PHP_SESSION_ACTIVE) return false;
    return !empty($_SESSION['csgo_admin_user']);
}

function current_admin(): string {
    if (!admin_logged_in()) return '';
    return (string)$_SESSION['csgo_admin_user'];
}

function csrf_token(): string {
    bootstrap_session();
    if (empty($_SESSION['csrf_token']) || !is_string($_SESSION['csrf_token'])) {
        $_SESSION['csrf_token'] = bin2hex(random_bytes(24));
    }
    return $_SESSION['csrf_token'];
}

function csrf_check(?string $token): bool {
    bootstrap_session();
    return is_string($token) && !empty($_SESSION['csrf_token']) && hash_equals($_SESSION['csrf_token'], $token);
}

function set_flash(string $msg, string $type = 'ok'): void {
    bootstrap_session();
    $_SESSION['flash'] = ['msg' => $msg, 'type' => $type];
}

function take_flash(): ?array {
    bootstrap_session();
    if (empty($_SESSION['flash']) || !is_array($_SESSION['flash'])) return null;
    $f = $_SESSION['flash'];
    unset($_SESSION['flash']);
    return $f;
}

function redirect(string $url): void {
    header('Location: ' . $url);
    exit;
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

function mode_class(int $mode): string {
    if ($mode === 2) return 'retakes';
    if ($mode === 1) return 'dm';
    return 'classic';
}

function fmt_time(int $ts): string {
    if ($ts <= 0) return '-';
    return date('d.m.Y H:i', $ts);
}

function fmt_date(int $ts): string {
    if ($ts <= 0) return '-';
    return date('d.m.Y', $ts);
}

function fmt_duration(int $sec): string {
    if ($sec <= 0) return '-';
    if ($sec >= 3600) {
        $h = intdiv($sec, 3600);
        $m = intdiv($sec % 3600, 60);
        return sprintf('%dh %02dm', $h, $m);
    }
    $m = intdiv($sec, 60);
    $s = $sec % 60;
    return sprintf('%d:%02d', $m, $s);
}

function level_xp_total(int $level): int {
    return 50 * $level * max(0, $level - 1);
}

function team_label(int $team): string {
    if ($team === 1) return 'T';
    if ($team === 2) return 'CT';
    return 'SPEC';
}

function team_class(int $team): string {
    if ($team === 1) return 'team-t';
    if ($team === 2) return 'team-ct';
    return 'team-spec';
}

function role_name(int $flag): string {
    if ($flag === 3) return 'Lider';
    if ($flag === 2) return 'Zamenik';
    if ($flag === 1) return 'Clan';
    return 'Bez klana';
}

// ===========================================================================
// A2S (UDP): live info + player list
// ===========================================================================

function a2s_read_cstring(string $data, int &$off): string {
    $len = strlen($data);
    $start = $off;
    while ($off < $len && $data[$off] !== "\x00") $off++;
    $s = substr($data, $start, $off - $start);
    if ($off < $len) $off++;
    return $s;
}

function a2s_exchange(string $request, float $timeout = 1.0): ?string {
    $c = cfg();
    $fp = @stream_socket_client('udp://' . $c['server_host'] . ':' . (int)$c['server_port'], $errno, $errstr, $timeout);
    if (!$fp) return null;
    stream_set_timeout($fp, (int)floor($timeout), (int)(($timeout - floor($timeout)) * 1000000));

    fwrite($fp, $request);
    $data = @fread($fp, 4096);
    if ($data === false || strlen($data) < 5) {
        fclose($fp);
        return null;
    }

    // Challenge (0x41): ponovi zahtev sa challenge-om
    if (ord($data[4]) === 0x41 && strlen($data) >= 9 && (ord($data[0]) === 0xFF)) {
        $payload = substr($request, 4);
        $challenge = substr($data, 5, 4);
        // A2S_PLAYER zahteva 0xFFFFFFFF challenge u zahtevu; A2S_INFO trazi 4 bajta na kraju
        if (substr($payload, 0, 1) === 'U') {
            $payload = "U" . $challenge;
        } else {
            $payload .= $challenge;
        }
        fwrite($fp, "\xFF\xFF\xFF\xFF" . $payload);
        $data = @fread($fp, 4096);
        if ($data === false || strlen($data) < 5) {
            fclose($fp);
            return null;
        }
    }
    fclose($fp);
    return $data;
}

function a2s_info(): ?array {
    $data = a2s_exchange("\xFF\xFF\xFF\xFFTSource Engine Query\x00", 1.0);
    if ($data === null) return null;
    $c = cfg();

    if (strlen($data) >= 6 && substr($data, 0, 4) === "\xFF\xFF\xFF\xFF" && ord($data[4]) === 0x41 && strlen($data) >= 9) {
        // Neki serveri vrate challenge na prvi INFO upit - probaj ponovo
        $data = a2s_exchange("\xFF\xFF\xFF\xFFTSource Engine Query\x00" . substr($data, 5, 4), 1.0);
        if ($data === null) return null;
    }

    $type = ord($data[4] ?? "\x00");
    $off = 5;

    if ($type === 0x49) { // Source / ReHLDS A2S_INFO
        if (strlen($data) < 10) return null;
        $off++; // protocol
        $name = a2s_read_cstring($data, $off);
        $map = a2s_read_cstring($data, $off);
        $folder = a2s_read_cstring($data, $off);
        $game = a2s_read_cstring($data, $off);
        $off += 2; // app id
        $players = ord($data[$off++] ?? "\x00");
        $maxplayers = ord($data[$off++] ?? "\x00");
        $bots = ord($data[$off++] ?? "\x00");
        return [
            'name' => $name,
            'map' => $map,
            'game' => $game,
            'players' => $players,
            'humans' => max(0, $players - $bots),
            'maxplayers' => $maxplayers,
            'bots' => $bots,
            'address' => (string)$c['server_public_ip'] . ':' . (int)$c['server_port'],
            'online' => true,
        ];
    }

    if ($type === 0x6D) { // stari GoldSrc odgovor
        $address = a2s_read_cstring($data, $off);
        $name = a2s_read_cstring($data, $off);
        $map = a2s_read_cstring($data, $off);
        $folder = a2s_read_cstring($data, $off);
        $game = a2s_read_cstring($data, $off);
        $players = ord($data[$off++] ?? "\x00");
        $maxplayers = ord($data[$off++] ?? "\x00");
        return [
            'name' => $name,
            'map' => $map,
            'game' => $game,
            'players' => $players,
            'humans' => $players,
            'maxplayers' => $maxplayers,
            'bots' => 0,
            'address' => (string)$c['server_public_ip'] . ':' . (int)$c['server_port'],
            'online' => true,
        ];
    }

    return null;
}

function a2s_players(): array {
    $data = a2s_exchange("\xFF\xFF\xFF\xFFU\xFF\xFF\xFF\xFF", 1.0);
    if ($data === null || strlen($data) < 6) return [];
    if (ord($data[4]) !== 0x44) return []; // 'D' = A2S_PLAYER response

    $count = ord($data[5]);
    $off = 6;
    $rows = [];
    for ($i = 0; $i < $count; $i++) {
        if ($off >= strlen($data)) break;
        $off++; // index
        $name = a2s_read_cstring($data, $off);
        if ($off + 8 > strlen($data)) break;
        $score = unpack('l', substr($data, $off, 4))[1] ?? 0;
        $off += 4;
        $dur = unpack('g', substr($data, $off, 4))[1] ?? 0;
        $off += 4;
        $rows[] = [
            'name' => clean_utf8($name),
            'score' => (int)$score,
            'time' => (float)$dur,
            'time_fmt' => fmt_duration(max(0, (int)$dur)),
        ];
    }
    return $rows;
}

// ===========================================================================
// RCON (ReHLDS/HLDS UDP) - admin panel
// ===========================================================================

function rcon_command(string $command, float $timeout = 1.2): ?string {
    $c = cfg();
    $password = (string)($c['rcon_password'] ?? '');
    if ($password === '' || $command === '') return null;

    $fp = @stream_socket_client('udp://' . $c['server_host'] . ':' . (int)$c['server_port'], $errno, $errstr, 1.0);
    if (!$fp) return null;

    $read_packets = function(float $waitSec) use ($fp): array {
        $packets = [];
        $end = microtime(true) + $waitSec;
        stream_set_blocking($fp, false);
        while (microtime(true) < $end) {
            $r = [$fp];
            $w = $e = null;
            $left = (int)max(0, ($end - microtime(true)) * 1000000);
            $n = @stream_select($r, $w, $e, 0, min($left, 120000));
            if ($n === false) break;
            if ($n > 0) {
                $d = @fread($fp, 65535);
                if ($d !== false && $d !== '') {
                    $packets[] = $d;
                    // nakon prvog paketa sacekaj kratko za eventualne dodatne fragmente
                    $end = min($end, microtime(true) + 0.12);
                }
            } elseif ($packets) {
                break;
            }
        }
        return $packets;
    };

    $strip_packets = function(array $packets): string {
        $out = '';
        foreach ($packets as $p) {
            if (substr($p, 0, 4) === "\xFF\xFF\xFF\xFF") $p = substr($p, 4);
            if ($p !== '' && $p[0] === 'l') $p = substr($p, 1);
            $out .= str_replace("\x00", '', $p);
        }
        return trim($out);
    };

    stream_set_blocking($fp, false);
    fwrite($fp, "\xFF\xFF\xFF\xFFchallenge rcon\n");
    $challenge = null;
    $first = $read_packets(0.35);
    $joined = $strip_packets($first);
    if (preg_match('/challenge\s+rcon\s+(\d+)/i', $joined, $m)) {
        $challenge = $m[1];
    } elseif (preg_match('/^\s*(\d+)\s*$/', $joined, $m)) {
        $challenge = $m[1];
    }

    if ($challenge !== null) {
        $line = "rcon $challenge $password $command\n";
    } else {
        $line = "rcon $password $command\n";
    }
    fwrite($fp, "\xFF\xFF\xFF\xFF" . $line);
    $replies = $read_packets($timeout);
    fclose($fp);

    if (!$replies) return null;
    return $strip_packets($replies);
}

function rcon_status(): ?array {
    static $done = false, $cache = null;
    if ($done) return $cache;
    $done = true;
    $raw = rcon_command('status');
    if ($raw === null) return $cache = null;

    $result = ['raw' => $raw, 'hostname' => '', 'map' => '', 'players' => []];
    foreach (preg_split('/\r?\n/', $raw) as $line) {
        if (preg_match('/^\s*hostname:\s*(.*)$/i', $line, $m)) {
            $result['hostname'] = trim($m[1]);
        } elseif (preg_match('/^\s*map\s*:\s*(\S+)/i', $line, $m)) {
            $result['map'] = trim($m[1]);
        } elseif (preg_match('/^#\s*(\d+)\s+"(.*)"\s+(\d+)\s+(\S+)\s+(-?\d+)\s+(\S+)\s+(\d+)\s+(\d+)(?:\s+(\S+))?/', $line, $m)) {
            $result['players'][] = [
                'slot' => (int)$m[1],
                'name' => $m[2],
                'userid' => (int)$m[3],
                'uniqueid' => $m[4],
                'frag' => (int)$m[5],
                'time' => $m[6],
                'ping' => (int)$m[7],
                'loss' => (int)$m[8],
                'adr' => $m[9] ?? '',
                'is_bot' => strtoupper($m[4]) === 'BOT',
            ];
        }
    }
    return $cache = $result;
}

// ===========================================================================
// DB helpers
// ===========================================================================

function fetch_one(mysqli $db, string $sql, string $types = '', array $params = []): ?array {
    $stmt = $db->prepare($sql);
    if (!$stmt) return null;
    if ($types !== '') $stmt->bind_param($types, ...$params);
    if (!$stmt->execute()) { $stmt->close(); return null; }
    $res = $stmt->get_result();
    $row = $res ? $res->fetch_assoc() : null;
    $stmt->close();
    return $row ?: null;
}

function fetch_all(mysqli $db, string $sql, string $types = '', array $params = []): array {
    $stmt = $db->prepare($sql);
    if (!$stmt) return [];
    if ($types !== '') $stmt->bind_param($types, ...$params);
    if (!$stmt->execute()) { $stmt->close(); return []; }
    $res = $stmt->get_result();
    $rows = [];
    if ($res) {
        while ($r = $res->fetch_assoc()) $rows[] = $r;
    }
    $stmt->close();
    return $rows;
}

function db_scalar(mysqli $db, string $sql, string $types = '', array $params = []) {
    $row = fetch_one($db, $sql, $types, $params);
    return $row ? reset($row) : null;
}

// ===========================================================================
// Player / clan shared stats
// ===========================================================================

function player_agg(mysqli $db, string $steamid): array {
    $agg = fetch_one($db,
        "SELECT COUNT(*) AS matches_played,
                COALESCE(SUM(kills), 0) AS kills,
                COALESCE(SUM(deaths), 0) AS deaths,
                COALESCE(SUM(damage), 0) AS damage,
                COALESCE(SUM(hs), 0) AS hs,
                COALESCE(SUM(rounds), 0) AS rounds,
                COALESCE(SUM(mvp), 0) AS mvp,
                COALESCE(SUM(won), 0) AS wins
         FROM csgo_match_players WHERE steamid = ?",
        's', [$steamid]
    ) ?? [];
    $kills = (int)($agg['kills'] ?? 0);
    $deaths = (int)($agg['deaths'] ?? 0);
    $damage = (int)($agg['damage'] ?? 0);
    $rounds = (int)($agg['rounds'] ?? 0);
    $hs = (int)($agg['hs'] ?? 0);
    $matches = (int)($agg['matches_played'] ?? 0);
    $wins = (int)($agg['wins'] ?? 0);
    return [
        'matches' => $matches,
        'wins' => $wins,
        'losses' => max(0, $matches - $wins),
        'win_rate' => $matches > 0 ? ($wins * 100.0 / $matches) : 0.0,
        'kills' => $kills,
        'deaths' => $deaths,
        'kd' => $deaths > 0 ? $kills / $deaths : (float)$kills,
        'damage' => $damage,
        'rounds' => $rounds,
        'adr' => $rounds > 0 ? $damage / $rounds : 0.0,
        'hs' => $hs,
        'hs_pct' => $kills > 0 ? ($hs * 100.0 / $kills) : 0.0,
        'mvp' => (int)($agg['mvp'] ?? 0),
    ];
}

function player_history(mysqli $db, string $steamid, int $limit = 30, int $offset = 0): array {
    $limit = max(1, min(100, $limit));
    $offset = max(0, $offset);
    return fetch_all($db,
        "SELECT m.id, m.`map`, m.mode, m.score_t, m.score_ct, m.rounds AS match_rounds, m.created,
                p.team, p.kills, p.deaths, p.damage, p.hs, p.rounds AS prows, p.mvp, p.won,
                p.elo_before, p.elo_after
         FROM csgo_match_players p
         JOIN csgo_matches m ON m.id = p.match_id
         WHERE p.steamid = ?
         ORDER BY m.id DESC LIMIT ? OFFSET ?",
        'sii', [$steamid, $limit, $offset]
    );
}

function player_recent_form(mysqli $db, string $steamid, int $limit = 10): array {
    $rows = player_history($db, $steamid, $limit);
    return array_reverse($rows);
}

function player_elo_series(mysqli $db, string $steamid, int $limit = 30): array {
    $rows = fetch_all($db,
        "SELECT m.id, m.created, m.`map`, m.mode, p.elo_before, p.elo_after, p.won
         FROM csgo_match_players p
         JOIN csgo_matches m ON m.id = p.match_id
         WHERE p.steamid = ?
         ORDER BY m.id DESC LIMIT ?",
        'si', [$steamid, max(1, min(100, $limit))]
    );
    return array_reverse($rows);
}

function player_clan(mysqli $db, string $steamid): ?array {
    return fetch_one($db,
        "SELECT c.id, c.name, c.level, c.money, c.kills, c.wins, c.members AS member_count,
                m.flag, m.deposit, m.withdraw
         FROM csgo_clans_members m
         JOIN csgo_clans c ON c.id = m.clan
         WHERE m.steamid = ? AND m.clan > 0 LIMIT 1",
        's', [$steamid]
    );
}

function player_longest_win_streak(mysqli $db, string $steamid): int {
    $rows = fetch_all($db,
        "SELECT p.won FROM csgo_match_players p
         JOIN csgo_matches m ON m.id = p.match_id
         WHERE p.steamid = ? ORDER BY m.id ASC",
        's', [$steamid]
    );
    $cur = 0; $best = 0;
    foreach ($rows as $r) {
        if ((int)$r['won'] === 1) { $cur++; if ($cur > $best) $best = $cur; }
        else $cur = 0;
    }
    return $best;
}

function form_pills(array $rowsOldestFirst): string {
    if (!$rowsOldestFirst) return '<span class="muted">nema meceva</span>';
    $html = '<div class="form-pills">';
    foreach ($rowsOldestFirst as $m) {
        $won = (int)$m['won'] === 1;
        $cls = $won ? 'win' : 'loss';
        $title = ($won ? 'Pobeda' : 'Poraz') . ' - ' . $m['map'] . ' (' . (int)$m['score_t'] . ':' . (int)$m['score_ct'] . ') ' . fmt_date((int)$m['created']);
        $html .= '<a class="pill ' . $cls . '" href="match.php?id=' . (int)$m['id'] . '" title="' . h($title) . '">' . ($won ? 'W' : 'L') . '</a>';
    }
    $html .= '</div>';
    return $html;
}

function render_line_chart(array $series, int $height = 230, string $emptyText = 'Nema dovoljno podataka za graf.'): string {
    $allPoints = [];
    foreach ($series as $s) {
        foreach ($s['points'] as $p) $allPoints[] = $p;
    }
    if (count($allPoints) < 2) {
        return '<div class="chart-empty">' . h($emptyText) . '</div>';
    }

    $minX = INF; $maxX = -INF; $minY = INF; $maxY = -INF;
    foreach ($allPoints as $p) {
        $minX = min($minX, (float)$p['x']); $maxX = max($maxX, (float)$p['x']);
        $minY = min($minY, (float)$p['y']); $maxY = max($maxY, (float)$p['y']);
    }
    if ($maxX <= $minX) $maxX = $minX + 1;
    $padY = max(5.0, ($maxY - $minY) * 0.12);
    $minY -= $padY; $maxY += $padY;
    if ($maxY <= $minY) $maxY = $minY + 1;

    $w = 720.0; $h = (float)$height;
    $left = 52.0; $right = 16.0; $top = 16.0; $bottom = 30.0;
    $plotW = $w - $left - $right;
    $plotH = $h - $top - $bottom;

    $sx = fn(float $x): float => $left + (($x - $minX) / ($maxX - $minX)) * $plotW;
    $sy = fn(float $y): float => $top + (1.0 - (($y - $minY) / ($maxY - $minY))) * $plotH;

    $svg = '<div class="chart-wrap"><svg class="chart-svg" viewBox="0 0 ' . (int)$w . ' ' . (int)$h . '" role="img" aria-label="ELO graf">';
    $svg .= '<rect x="0" y="0" width="' . (int)$w . '" height="' . (int)$h . '" rx="12" fill="rgba(255,255,255,0.02)"/>';

    $steps = 4;
    for ($i = 0; $i <= $steps; $i++) {
        $val = $minY + ($maxY - $minY) * ($i / $steps);
        $y = $sy($val);
        $svg .= '<line x1="' . $left . '" y1="' . round($y, 1) . '" x2="' . ($w - $right) . '" y2="' . round($y, 1) . '" stroke="rgba(255,255,255,0.07)" stroke-width="1"/>';
        $svg .= '<text x="' . ($left - 8) . '" y="' . round($y + 4, 1) . '" text-anchor="end" class="chart-label">' . h(number_format($val, 0)) . '</text>';
    }

    foreach ($series as $s) {
        $pts = $s['points'];
        if (!$pts) continue;
        $color = $s['color'] ?? '#f0a500';
        $coords = [];
        foreach ($pts as $p) $coords[] = round($sx((float)$p['x']), 1) . ',' . round($sy((float)$p['y']), 1);
        if (count($coords) > 1) {
            $svg .= '<polyline fill="none" stroke="' . h($color) . '" stroke-width="2.5" stroke-linejoin="round" stroke-linecap="round" points="' . implode(' ', $coords) . '"/>';
        }
        foreach ($pts as $idx => $p) {
            $isLast = $idx === count($pts) - 1;
            $cx = round($sx((float)$p['x']), 1); $cy = round($sy((float)$p['y']), 1);
            if ($isLast || count($pts) <= 12) {
                $svg .= '<circle cx="' . $cx . '" cy="' . $cy . '" r="' . ($isLast ? 4 : 2.2) . '" fill="' . h($color) . '" stroke="#0b1016" stroke-width="1.5"><title>' . h(($p['label'] ?? '') . ': ' . number_format((float)$p['y'], 1)) . '</title></circle>';
            }
        }
    }
    $svg .= '</svg>';

    $legend = '';
    if (count($series) > 1 || !empty($series[0]['name'])) {
        $legend .= '<div class="chart-legend">';
        foreach ($series as $s) {
            $last = $s['points'] ? end($s['points']) : null;
            $legend .= '<span class="legend-item"><i style="background:' . h($s['color'] ?? '#f0a500') . '"></i>' . h($s['name'] ?? '') . ($last ? ' <b>' . h(number_format((float)$last['y'], 1)) . '</b>' : '') . '</span>';
        }
        $legend .= '</div>';
    }
    return $svg . $legend . '</div>';
}

function player_initials(string $name): string {
    $name = trim($name);
    if ($name === '') return '?';
    $parts = preg_split('/[\s_\-\|]+/', $name);
    $a = strtoupper(substr($parts[0] ?? '', 0, 1));
    $b = isset($parts[1]) ? strtoupper(substr($parts[1], 0, 1)) : '';
    return $a . $b;
}

// ===========================================================================
// Layout
// ===========================================================================

function page_header(string $title, string $active = ''): void {
    bootstrap_session();
    $c = cfg();
    $site = $c['site_title'];
    $nav = [
        'index' => ['index.php', 'Pregled'],
        'players' => ['players.php', 'Igrači'],
        'leaderboards' => ['leaderboards.php', 'Rang liste'],
        'matches' => ['matches.php', 'Mečevi'],
        'clans' => ['clans.php', 'Klanovi'],
        'compare' => ['compare.php', 'Uporedi'],
    ];
    echo '<!DOCTYPE html><html lang="sr"><head><meta charset="utf-8">';
    echo '<meta name="viewport" content="width=device-width, initial-scale=1">';
    echo '<title>' . h($title) . ' - ' . h($site) . '</title>';
    echo '<link rel="stylesheet" href="' . h(asset('style.css')) . '">';
    echo '<script src="' . h(asset('app.js')) . '" defer></script>';
    echo '</head><body>';
    echo '<div class="top-glow"></div>';
    echo '<header class="site-header"><div class="wrap header-inner">';
    echo '<a class="brand" href="index.php"><span class="brand-mark">CS</span><span><b>' . h($site) . '</b><small>ReHLDS · AMXX 1.10 · stats panel</small></span></a>';
    echo '<nav class="main-nav" aria-label="Glavna navigacija">';
    foreach ($nav as $key => [$href, $label]) {
        echo '<a class="' . ($active === $key ? 'active' : '') . '" href="' . $href . '">' . h($label) . '</a>';
    }
    if (admin_logged_in()) {
        echo '<a class="nav-admin ' . ($active === 'admin' ? 'active' : '') . '" href="admin.php">Admin</a>';
    } else {
        echo '<a class="nav-admin" href="admin.php">Prijava</a>';
    }
    echo '</nav></div></header>';
    echo '<main class="wrap main-content">';
    $flash = take_flash();
    if ($flash) {
        echo '<div class="flash flash-' . h($flash['type'] ?? 'ok') . '">' . h($flash['msg'] ?? '') . '</div>';
    }
}

function page_footer(): void {
    echo '</main><footer class="site-footer"><div class="wrap footer-inner">';
    echo '<span>CS:GO Remake 1.6 &middot; ReHLDS / AMXX 1.10</span>';
    echo '<span>Podaci uživo iz baze i servera</span>';
    echo '</div></footer></body></html>';
}

function render_live_players(array $players): string {
    $humans = [];
    foreach ($players as $p) {
        $n = trim((string)($p['name'] ?? ''));
        if ($n === '') continue;
        if (preg_match('/^yapb[_.]/i', $n)) continue;
        if (stripos($n, '[BOT]') !== false) continue;
        $humans[] = $p;
    }
    if (!$humans) {
        return '<div class="live-empty">Trenutno nema ljudi na serveru (samo botovi ili je server prazan).</div>';
    }
    $html = '<ul class="live-player-list">';
    foreach ($humans as $p) {
        $html .= '<li><span class="live-player-name">' . h($p['name']) . '</span>'
            . '<span class="live-player-meta">' . h($p['time_fmt'] ?? fmt_duration((int)($p['time'] ?? 0)))
            . ' · ' . (int)($p['score'] ?? 0) . ' fragova</span></li>';
    }
    $html .= '</ul>';
    return $html;
}

function page_error(string $title, string $message, string $active = ''): void {
    page_header($title, $active);
    echo '<div class="empty-state"><h1>' . h($title) . '</h1><p>' . h($message) . '</p><p><a class="btn" href="index.php">Nazad na pregled</a></p></div>';
    page_footer();
    exit;
}
