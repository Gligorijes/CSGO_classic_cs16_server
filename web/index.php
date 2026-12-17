<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$c = cfg();
$status = a2s_info();
$livePlayers = $status ? a2s_players() : [];

$top = fetch_all($db,
    "SELECT r.steamid, r.name, r.rank, r.elorank, r.kills, r.time, COALESCE(l.level, 1) AS level
     FROM csgo_ranks r
     LEFT JOIN csgo_levels l ON l.steamid = r.steamid
     WHERE r.name <> ''
     ORDER BY r.elorank DESC, r.kills DESC
     LIMIT 5"
);

$matches = fetch_all($db,
    "SELECT id, `map`, mode, score_t, score_ct, rounds, duration, created
     FROM csgo_matches ORDER BY id DESC LIMIT 6"
);

$totalPlayers = (int)(db_scalar($db, "SELECT COUNT(*) FROM csgo_ranks WHERE kills > 0") ?? 0);
$totalMatches = (int)(db_scalar($db, "SELECT COUNT(*) FROM csgo_matches") ?? 0);
$totalTime = (int)(db_scalar($db, "SELECT COALESCE(SUM(time), 0) FROM csgo_ranks") ?? 0);
$totalClans = (int)(db_scalar($db, "SELECT COUNT(*) FROM csgo_clans") ?? 0);

page_header('Pregled', 'index');
?>

<div class="live-banner">
    <section class="live-main <?= $status ? '' : 'is-offline' ?>" data-live-card>
        <div class="live-kicker">
            <a class="live-status" href="api.php" target="_blank" rel="noopener">
                <span class="live-dot"></span>
                <span data-live="badge" class="<?= $status ? 'status-online' : 'status-offline' ?>"><?= $status ? 'ONLINE' : 'OFFLINE' ?></span>
            </a>
            <span class="live-updated" data-live="updated">Podaci se osvežavaju automatski</span>
        </div>
        <div class="live-server-name" data-live="name"><?= h($status['name'] ?? $c['site_title']) ?></div>
        <div class="live-address">
            <span class="copy-chip">
                <span data-live="address"><?= h(($c['server_public_ip'] ?? '') . ':' . (int)($c['server_port'] ?? 27015)) ?></span>
                <button type="button" class="btn-ghost" data-copy="<?= h(($c['server_public_ip'] ?? '') . ':' . (int)($c['server_port'] ?? 27015)) ?>">Kopiraj IP</button>
            </span>
            <span class="badge blue">CS 1.6 · ReHLDS · CS:GO Mod</span>
        </div>
        <div class="live-metrics">
            <div class="live-metric">
                <div class="label">Mapa</div>
                <div class="val" data-live="map"><?= h($status['map'] ?? '-') ?></div>
            </div>
            <div class="live-metric">
                <div class="label">Igrači</div>
                <div class="val"><span data-live="players"><?= $status ? (int)$status['players'] . '/' . (int)$status['maxplayers'] : '0/0' ?></span> <small data-live="bots"><?= ($status && $status['bots'] > 0) ? '+' . (int)$status['bots'] . ' botova' : '' ?></small></div>
            </div>
            <div class="live-metric">
                <div class="label">Ljudi online</div>
                <div class="val" data-live="humans"><?= $status ? (int)$status['humans'] : 0 ?></div>
            </div>
        </div>
        <div class="quick-links">
            <a class="quick-link" href="leaderboards.php">🏆 Rang liste</a>
            <a class="quick-link" href="players.php">🔎 Pronađi igrača</a>
            <a class="quick-link" href="matches.php">🗂 Mečevi</a>
            <a class="quick-link" href="compare.php">⚔ Uporedi igrače</a>
            <a class="quick-link" href="clans.php">🛡 Klanovi</a>
        </div>
    </section>

    <aside class="live-side">
        <div class="head">
            <h3 style="margin:0">Igrači na serveru</h3>
            <span class="badge">uživo</span>
        </div>
        <div data-live="players-list" id="live-players">
            <?php if ($status): ?>
                <?= render_live_players($livePlayers) ?>
            <?php else: ?>
                <div class="live-empty">Server je trenutno offline ili ne odgovara na upite.</div>
            <?php endif; ?>
        </div>
        <div class="small muted" style="margin-top:auto">Pridruži se: u CS 1.6 konzoli ukucaj <code>connect <?= h(($c['server_public_ip'] ?? '') . ':' . (int)($c['server_port'] ?? 27015)) ?></code></div>
    </aside>
</div>

<div class="grid">
    <div class="card stat-card accent">
        <div class="label">Registrovanih igrača</div>
        <div class="value"><?= $totalPlayers ?></div>
        <div class="sub">igrača sa zabeleženim killovima</div>
    </div>
    <div class="card stat-card blue">
        <div class="label">Odigranih mečeva</div>
        <div class="value"><?= $totalMatches ?></div>
        <div class="sub">Klasika / Mix / Retakes</div>
    </div>
    <div class="card stat-card green">
        <div class="label">Ukupno vreme na serveru</div>
        <div class="value"><?= h(fmt_duration($totalTime)) ?></div>
        <div class="sub">zbir svih igrača</div>
    </div>
    <div class="card stat-card">
        <div class="label">Klanovi</div>
        <div class="value"><?= $totalClans ?></div>
        <div class="sub">aktivni klanovi u bazi</div>
    </div>
</div>

<div class="grid-2" style="margin-top:20px">
    <section>
        <h2>Top 5 ELO</h2>
        <?php if (!$top): ?>
            <div class="empty-state"><p>Još nema igrača u bazi.</p></div>
        <?php else: ?>
        <div class="table-wrap">
            <table>
                <thead><tr><th>#</th><th>Igrač</th><th>Rank</th><th class="num">ELO</th><th class="num">Lvl</th><th class="num">Killovi</th></tr></thead>
                <tbody>
                <?php foreach ($top as $i => $r): ?>
                    <tr>
                        <td class="muted"><?= $i + 1 ?></td>
                        <td>
                            <a class="name-cell" href="player.php?steamid=<?= urlencode($r['steamid']) ?>">
                                <span class="avatar avatar-sm <?= $i === 0 ? 'orange' : '' ?>"><?= h(player_initials($r['name'])) ?></span>
                                <span><?= h($r['name']) ?></span>
                            </a>
                        </td>
                        <td><span class="badge"><?= h(rank_name((int)$r['rank'])) ?></span></td>
                        <td class="num"><strong><?= number_format((float)$r['elorank'], 1) ?></strong></td>
                        <td class="num"><?= (int)$r['level'] ?></td>
                        <td class="num"><?= (int)$r['kills'] ?></td>
                    </tr>
                <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <div style="margin-top:10px"><a class="btn btn-ghost btn-sm" href="leaderboards.php">Sve rang liste →</a></div>
        <?php endif; ?>
    </section>

    <section>
        <h2>Poslednji mečevi</h2>
        <?php if (!$matches): ?>
            <div class="empty-state"><p>Još nema zabeleženih mečeva. Odigrajte mapu (Klasika/Mix/Retakes) da bi se meč upisao.</p></div>
        <?php else: ?>
        <div class="table-wrap">
            <table>
                <thead><tr><th>#</th><th>Mapa</th><th>Režim</th><th class="num">Rezultat</th><th>Datum</th></tr></thead>
                <tbody>
                <?php foreach ($matches as $m): ?>
                    <tr>
                        <td><a href="match.php?id=<?= (int)$m['id'] ?>">#<?= (int)$m['id'] ?></a></td>
                        <td><a href="match.php?id=<?= (int)$m['id'] ?>"><?= h($m['map']) ?></a></td>
                        <td><span class="badge mode-<?= h(mode_class((int)$m['mode'])) ?>"><?= h(mode_name((int)$m['mode'])) ?></span></td>
                        <td class="num"><strong><?= (int)$m['score_t'] ?> : <?= (int)$m['score_ct'] ?></strong></td>
                        <td class="small muted"><?= h(fmt_date((int)$m['created'])) ?></td>
                    </tr>
                <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <div style="margin-top:10px"><a class="btn btn-ghost btn-sm" href="matches.php">Svi mečevi →</a></div>
        <?php endif; ?>
    </section>
</div>

<?php page_footer(); ?>
