<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

bootstrap_session();

$cfg = cfg();
$adminUsers = $cfg['admin_users'] ?? [];

$ACTIONS = [
    'gag:10' => ['gag', 10, 'Gag 10 minuta'],
    'gag:60' => ['gag', 60, 'Gag 60 minuta'],
    'ungag:0' => ['ungag', 0, 'Ukloni gag'],
    'slay:0' => ['slay', 0, 'Slay'],
    'kick:0' => ['kick', 0, 'Kick'],
    'ban:30' => ['ban', 30, 'Ban 30 minuta'],
    'ban:0' => ['ban', 0, 'Trajni ban'],
];

function admin_render_player_rows(?array $rcon, array $actions, string $csrf): string {
    if ($rcon === null) {
        return '<tr><td colspan="6" class="muted">Server ne odgovara na RCON status. Proveri da li je server online i da li je RCON lozinka ispravna u config.php.</td></tr>';
    }
    $players = $rcon['players'] ?? [];
    if (!$players) {
        return '<tr><td colspan="6" class="muted">Trenutno nema igrača na serveru.</td></tr>';
    }
    $html = '';
    foreach ($players as $p) {
        $html .= '<tr>';
        $html .= '<td class="muted">#' . (int)$p['slot'] . '</td>';
        $html .= '<td><strong>' . h($p['name']) . '</strong>' . ($p['is_bot'] ? ' <span class="badge">BOT</span>' : ' <span class="badge blue">IGRAČ</span>') . '</td>';
        $html .= '<td class="mono-cell">' . h($p['uniqueid']) . ' <span class="muted">· uid #' . (int)$p['userid'] . '</span></td>';
        $html .= '<td class="num">' . (int)$p['ping'] . ' ms</td>';
        $html .= '<td class="num">' . h($p['time']) . '</td>';
        if ($p['is_bot']) {
            $html .= '<td class="muted small">Botovi se ne kažnjavaju.</td>';
        } else {
            $html .= '<td><form class="admin-player-form" method="post" action="admin.php">';
            $html .= '<input type="hidden" name="action" value="punish">';
            $html .= '<input type="hidden" name="csrf" value="' . h($csrf) . '">';
            $html .= '<input type="hidden" name="userid" value="' . (int)$p['userid'] . '">';
            $html .= '<select name="punish_action" aria-label="Akcija">';
            foreach ($actions as $key => [, , $label]) {
                $html .= '<option value="' . h($key) . '">' . h($label) . '</option>';
            }
            $html .= '</select>';
            $html .= '<input type="text" name="reason" maxlength="90" placeholder="Razlog (opciono)" autocomplete="off">';
            $html .= '<button type="submit">Primeni</button>';
            $html .= '</form></td>';
        }
        $html .= '</tr>';
    }
    return $html;
}

function admin_tail_file(string $path, int $maxBytes = 65536, int $maxLines = 250): string {
    if (!is_file($path) || !is_readable($path)) return '(fajl nije citljiv)';
    $size = filesize($path) ?: 0;
    $fp = @fopen($path, 'rb');
    if (!$fp) return '(ne mogu da otvorim fajl)';
    if ($size > $maxBytes) fseek($fp, -$maxBytes, SEEK_END);
    $data = stream_get_contents($fp);
    fclose($fp);
    if ($data === false) return '(greska pri citanju)';
    if ($size > $maxBytes) {
        $pos = strpos($data, "\n");
        if ($pos !== false) $data = substr($data, $pos + 1);
    }
    $data = str_replace(["\r\n", "\r"], "\n", $data);
    $lines = explode("\n", $data);
    if (count($lines) > $maxLines) $lines = array_slice($lines, -$maxLines);
    return implode("\n", $lines);
}

// AJAX fragment: live players rows (samo za prijavljenog admina)
if (isset($_GET['ajax']) && $_GET['ajax'] === 'players') {
    header('Content-Type: text/html; charset=utf-8');
    header('Cache-Control: no-store');
    if (!admin_logged_in()) {
        http_response_code(403);
        echo '';
        exit;
    }
    echo admin_render_player_rows(rcon_status(), $ACTIONS, csrf_token());
    exit;
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $action = (string)($_POST['action'] ?? '');
    if (!csrf_check($_POST['csrf'] ?? null)) {
        set_flash('Neispravan ili istekao CSRF token. Osveži stranicu i pokušaj ponovo.', 'error');
        redirect('admin.php');
    }

    if ($action === 'login') {
        $u = trim((string)($_POST['username'] ?? ''));
        $p = (string)($_POST['password'] ?? '');
        $fails = (int)($_SESSION['login_fail_count'] ?? 0);
        $until = (int)($_SESSION['login_fail_until'] ?? 0);
        if ($fails >= 5 && time() < $until) {
            set_flash('Previše neuspelih pokušaja. Pokušaj ponovo za ' . max(1, (int)ceil(($until - time()) / 60)) . ' min.', 'error');
            redirect('admin.php');
        }
        if (isset($adminUsers[$u]) && is_string($adminUsers[$u]) && password_verify($p, $adminUsers[$u])) {
            session_regenerate_id(true);
            $_SESSION['csgo_admin_user'] = $u;
            $_SESSION['csrf_token'] = bin2hex(random_bytes(24));
            $_SESSION['login_fail_count'] = 0;
            $_SESSION['login_fail_until'] = 0;
            set_flash('Uspešno si prijavljen kao ' . $u . '.');
            redirect('admin.php');
        }
        $fails++;
        $_SESSION['login_fail_count'] = $fails;
        if ($fails >= 5) $_SESSION['login_fail_until'] = time() + 600;
        set_flash('Pogrešno korisničko ime ili lozinka.', 'error');
        redirect('admin.php');
    }

    if ($action === 'logout') {
        unset($_SESSION['csgo_admin_user']);
        session_regenerate_id(true);
        set_flash('Odjavljen si iz admin panela.');
        redirect('admin.php');
    }

    if ($action === 'punish') {
        if (!admin_logged_in()) {
            set_flash('Nisi prijavljen.', 'error');
            redirect('admin.php');
        }
        $key = (string)($_POST['punish_action'] ?? '');
        if (!isset($ACTIONS[$key])) {
            set_flash('Nepoznata akcija.', 'error');
            redirect('admin.php');
        }
        [$act, $minutes, $label] = $ACTIONS[$key];
        $uid = (int)($_POST['userid'] ?? 0);
        if ($uid <= 0) {
            set_flash('Neispravan userid igrača.', 'error');
            redirect('admin.php');
        }
        $reason = trim((string)($_POST['reason'] ?? ''));
        $reason = preg_replace('/["\r\n;`\\\\]+/', ' ', $reason) ?? '';
        $reason = trim(preg_replace('/\s+/', ' ', $reason) ?? '');
        if (strlen($reason) > 90) $reason = substr($reason, 0, 90);
        if ($reason === '') $reason = 'web admin';
        $reason = preg_replace('/[^\x20-\x7E]/', '?', $reason) ?? 'web admin';

        $adminName = preg_replace('/[^A-Za-z0-9_.-]/', '', current_admin()) ?: 'web';
        $command = 'csgo_web_punish #' . $uid . ' ' . $act . ' ' . (int)$minutes . ' "' . $adminName . '" "' . $reason . '"';
        $resp = rcon_command($command);
        if ($resp === null) {
            set_flash('Server nije odgovorio na RCON komandu. Proveri da li je server online i RCON lozinku u config.php.', 'error');
        } else {
            $clean = preg_replace('/[^\x20-\x7E]/', '', $resp) ?? '';
            $clean = trim(preg_replace('/\s+/', ' ', $clean) ?? '');
            if (stripos($clean, 'nije nadjen') !== false || stripos($clean, 'nepoznata akcija') !== false) {
                set_flash('Greška: ' . $label . ' nije izvršen. Odgovor servera: ' . $clean, 'error');
            } else {
                $suffix = $clean !== '' ? ' Odgovor: ' . substr($clean, 0, 160) : '';
                set_flash('Komanda poslata serveru: ' . $label . ' (userid #' . $uid . ').' . $suffix, 'ok');
            }
        }
        redirect('admin.php');
    }
}

if (!admin_logged_in()) {
    page_header('Admin prijava', 'admin');
    ?>
    <div class="login-wrap">
        <div class="card login-card">
            <h1>Admin panel</h1>
            <p class="muted" style="margin-top:0">Prijavi se za live pregled igrača, kazne (gag/ungag/slay/kick/ban), istoriju kazni i logove servera.</p>
            <?php if (!$adminUsers): ?>
                <div class="flash flash-error">Nijedan admin nalog nije podešen. U <code>config.php</code> dodaj <code>admin_users</code> (username =&gt; password_hash).</div>
            <?php endif; ?>
            <form method="post" action="admin.php" autocomplete="off">
                <input type="hidden" name="action" value="login">
                <input type="hidden" name="csrf" value="<?= h(csrf_token()) ?>">
                <div class="field">
                    <label for="username">Korisničko ime</label>
                    <input id="username" type="text" name="username" required autofocus autocomplete="username">
                </div>
                <div class="field">
                    <label for="password">Lozinka</label>
                    <input id="password" type="password" name="password" required autocomplete="current-password">
                </div>
                <button type="submit">Prijavi se</button>
            </form>
            <p class="small muted" style="margin-bottom:0;margin-top:14px">Pristup je namenjen administratorima servera preko lokalne mreže.</p>
        </div>
    </div>
    <?php
    page_footer();
    exit;
}

$status = a2s_info();
$rcon = rcon_status();
$punishments = fetch_all($db = db(),
    "SELECT admin_name, target_name, target_steamid, action, reason, minutes, created
     FROM csgo_punishments ORDER BY id DESC LIMIT 20"
);
$matches = fetch_all($db,
    "SELECT id, `map`, mode, score_t, score_ct, rounds, created
     FROM csgo_matches ORDER BY id DESC LIMIT 10"
);
$totalPunishments = (int)(db_scalar($db, "SELECT COUNT(*) FROM csgo_punishments") ?? 0);

$logDirs = $cfg['log_dirs'] ?? [];
$logFiles = [];
foreach ($logDirs as $label => $dir) {
    if (!is_string($label) || !is_string($dir) || !is_dir($dir)) continue;
    $files = glob(rtrim($dir, "/\\") . DIRECTORY_SEPARATOR . '*.log') ?: [];
    usort($files, static fn($a, $b) => (filemtime($b) ?: 0) <=> (filemtime($a) ?: 0));
    foreach (array_slice($files, 0, 40) as $f) {
        if (!is_file($f)) continue;
        $base = basename($f);
        $key = $label . '|' . $base;
        $logFiles[$key] = ['label' => $label, 'file' => $base, 'path' => $f, 'mtime' => filemtime($f) ?: 0];
    }
}
uasort($logFiles, static fn($a, $b) => $b['mtime'] <=> $a['mtime']);
$selectedLog = (string)($_GET['log'] ?? '');
if ($selectedLog === '' || !isset($logFiles[$selectedLog])) {
    $selectedLog = (string)(array_key_first($logFiles) ?? '');
}
$logContent = $selectedLog !== '' ? admin_tail_file($logFiles[$selectedLog]['path']) : '';
$playersCount = $rcon ? count($rcon['players'] ?? []) : 0;

page_header('Admin panel', 'admin');
?>
<div class="page-head">
    <div>
        <h1>Admin panel</h1>
        <p>Prijavljen kao <strong><?= h(current_admin()) ?></strong> · akcije idu preko RCON-a i upisuju se u istoriju kazni.</p>
    </div>
    <div class="admin-bar">
        <a class="btn btn-ghost btn-sm" href="admin.php">↻ Osveži</a>
        <form method="post" action="admin.php">
            <input type="hidden" name="action" value="logout">
            <input type="hidden" name="csrf" value="<?= h(csrf_token()) ?>">
            <button class="btn-ghost btn-sm" type="submit">Odjavi se</button>
        </form>
    </div>
</div>

<div class="grid" style="margin-bottom:18px">
    <div class="card stat-card accent">
        <div class="label">Server status</div>
        <div class="value <?= $status ? 'status-online' : 'status-offline' ?>"><?= $status ? 'ONLINE' : 'OFFLINE' ?></div>
        <div class="sub"><?= $status ? h($status['name']) : 'A2S upit nije uspeo' ?></div>
    </div>
    <div class="card stat-card blue">
        <div class="label">Mapa / igrači</div>
        <div class="value" style="font-size:20px"><?= $status ? h($status['map']) : '-' ?></div>
        <div class="sub"><?= $status ? ((int)$status['players'] . '/' . (int)$status['maxplayers'] . ' ukupno · ' . (int)$status['humans'] . ' ljudi · ' . (int)$status['bots'] . ' botova') : 'Server nedostupan' ?></div>
    </div>
    <div class="card stat-card green">
        <div class="label">RCON status</div>
        <div class="value"><?= $rcon ? ($playersCount . ' igrača') : 'N/A' ?></div>
        <div class="sub"><?= $rcon ? 'Komande spremne za slanje' : 'Proveri RCON lozinku / server' ?></div>
    </div>
    <div class="card stat-card">
        <div class="label">Ukupno kazni</div>
        <div class="value"><?= $totalPunishments ?></div>
        <div class="sub">zabeleženo u csgo_punishments</div>
    </div>
</div>

<section class="card" id="admin-players" style="margin-bottom:18px">
    <div class="row" style="justify-content:space-between;margin-bottom:10px">
        <div>
            <h3 style="margin:0">Live igrači</h3>
            <div class="small muted">Lista se osvežava automatski na 8 sekundi (preko RCON <code>status</code>).</div>
        </div>
        <span class="live-updated" data-live="updated">RCON status</span>
    </div>
    <div class="table-wrap">
        <table>
            <thead><tr><th>#</th><th>Igrač</th><th>UniqueID</th><th class="num">Ping</th><th class="num">Vreme</th><th>Akcija</th></tr></thead>
            <tbody id="admin-player-rows">
                <?= admin_render_player_rows($rcon, $ACTIONS, csrf_token()) ?>
            </tbody>
        </table>
    </div>
</section>

<div class="admin-grid" style="margin-bottom:18px">
    <section class="card">
        <div class="row" style="justify-content:space-between;margin-bottom:10px">
            <h3 style="margin:0">Istorija kazni <span class="badge"><?= $totalPunishments ?></span></h3>
            <span class="small muted">poslednjih 20</span>
        </div>
        <?php if (!$punishments): ?>
            <p class="muted" style="margin:0">Još nema zabeleženih kazni.</p>
        <?php else: ?>
        <div class="table-wrap">
            <table>
                <thead><tr><th>Datum</th><th>Admin</th><th>Igrač</th><th>Akcija</th><th>Razlog</th><th class="num">Min</th></tr></thead>
                <tbody>
                <?php foreach ($punishments as $p): ?>
                    <tr>
                        <td class="small"><?= h(fmt_time((int)$p['created'])) ?></td>
                        <td><?= h($p['admin_name']) ?></td>
                        <td>
                            <?php if (str_starts_with((string)$p['target_steamid'], 'STEAM_')): ?>
                                <a href="player.php?steamid=<?= urlencode($p['target_steamid']) ?>"><?= h($p['target_name']) ?></a>
                            <?php else: ?>
                                <?= h($p['target_name']) ?>
                            <?php endif; ?>
                        </td>
                        <td><span class="badge"><?= h($p['action']) ?></span></td>
                        <td class="small"><?= h($p['reason']) ?></td>
                        <td class="num"><?= (int)$p['minutes'] ?></td>
                    </tr>
                <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <?php endif; ?>
    </section>

    <section class="card">
        <div class="row" style="justify-content:space-between;margin-bottom:10px">
            <h3 style="margin:0">Poslednji mečevi</h3>
            <a class="small" href="matches.php">svi →</a>
        </div>
        <?php if (!$matches): ?>
            <p class="muted" style="margin:0">Još nema zabeleženih mečeva.</p>
        <?php else: ?>
        <div class="table-wrap">
            <table>
                <thead><tr><th>#</th><th>Datum</th><th>Mapa</th><th class="num">Rezultat</th></tr></thead>
                <tbody>
                <?php foreach ($matches as $m): ?>
                    <tr>
                        <td><a href="match.php?id=<?= (int)$m['id'] ?>">#<?= (int)$m['id'] ?></a></td>
                        <td class="small"><?= h(fmt_date((int)$m['created'])) ?></td>
                        <td><a href="match.php?id=<?= (int)$m['id'] ?>"><?= h($m['map']) ?></a> <span class="badge mode-<?= h(mode_class((int)$m['mode'])) ?>"><?= h(mode_name((int)$m['mode'])) ?></span></td>
                        <td class="num"><strong><?= (int)$m['score_t'] ?> : <?= (int)$m['score_ct'] ?></strong></td>
                    </tr>
                <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <?php endif; ?>
    </section>
</div>

<section class="card">
    <h3 style="margin-bottom:10px">Logovi servera</h3>
    <?php if (!$logFiles): ?>
        <p class="muted" style="margin:0">Nema pronađenih log fajlova. Proveri <code>log_dirs</code> u config.php.</p>
    <?php else: ?>
    <form class="admin-log-controls" method="get" action="admin.php">
        <select name="log" data-autosubmit aria-label="Log fajl">
            <?php foreach ($logFiles as $key => $lf): ?>
                <option value="<?= h($key) ?>" <?= $key === $selectedLog ? 'selected' : '' ?>>
                    [<?= h($lf['label']) ?>] <?= h($lf['file']) ?> — <?= h(fmt_time((int)$lf['mtime'])) ?>
                </option>
            <?php endforeach; ?>
        </select>
        <noscript><button type="submit">Prikaži</button></noscript>
        <span class="small muted">Prikazano je poslednjih 250 linija (max 64 KB).</span>
    </form>
    <pre class="log-viewer"><?= h($logContent !== '' ? $logContent : '(prazan fajl)') ?></pre>
    <?php endif; ?>
</section>
<?php page_footer(); ?>
