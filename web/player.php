<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$steamid = trim((string)($_GET['steamid'] ?? ''));

if ($steamid === '') {
    page_header('Igrac');
    echo '<h1>Igrac nije izabran</h1><p class="muted">Nedostaje parametar <code>steamid</code>.</p><p><a href="players.php">Nazad na listu igraca</a></p>';
    page_footer();
    exit;
}

$rank = fetch_one($db,
    "SELECT r.*, COALESCE(l.level, 1) AS level, COALESCE(l.xp, 0) AS xp
     FROM csgo_ranks r
     LEFT JOIN csgo_levels l ON l.steamid = r.steamid
     WHERE r.steamid = ? LIMIT 1",
    's', [$steamid]
);

if (!$rank) {
    page_header('Igrac');
    echo '<h1>Igrac nije nadjen</h1><p class="muted">Nema podataka za SteamID <code>' . h($steamid) . '</code>.</p><p><a href="players.php">Nazad na listu igraca</a></p>';
    page_footer();
    exit;
}

$money = fetch_one($db, "SELECT money FROM csgo_data WHERE steamid = ? LIMIT 1", 's', [$steamid]);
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
);

$history = fetch_all($db,
    "SELECT m.id, m.`map`, m.mode, m.score_t, m.score_ct, m.rounds, m.created,
            p.team, p.kills, p.deaths, p.damage, p.hs, p.rounds AS prows, p.mvp, p.won,
            p.elo_before, p.elo_after
     FROM csgo_match_players p
     JOIN csgo_matches m ON m.id = p.match_id
     WHERE p.steamid = ?
     ORDER BY m.id DESC LIMIT 15",
    's', [$steamid]
);

$skins = fetch_all($db,
    "SELECT weapon, skin, `count` FROM csgo_skins WHERE steamid = ? ORDER BY weapon, skin LIMIT 100",
    's', [$steamid]
);

$punishments = fetch_all($db,
    "SELECT admin_name, action, reason, minutes, created
     FROM csgo_punishments WHERE target_steamid = ?
     ORDER BY id DESC LIMIT 10",
    's', [$steamid]
);

$matchesPlayed = (int)($agg['matches_played'] ?? 0);
$totalKills = (int)($agg['kills'] ?? 0);
$totalDeaths = (int)($agg['deaths'] ?? 0);
$totalDamage = (int)($agg['damage'] ?? 0);
$totalRounds = (int)($agg['rounds'] ?? 0);
$totalHS = (int)($agg['hs'] ?? 0);
$kd = $totalDeaths > 0 ? $totalKills / $totalDeaths : (float)$totalKills;
$adr = $totalRounds > 0 ? $totalDamage / $totalRounds : 0.0;
$hsPct = $totalKills > 0 ? ($totalHS * 100.0 / $totalKills) : 0.0;

page_header($rank['name']);
?>
<div class="page-title">
    <h1><?= h($rank['name']) ?> <span class="badge"><?= h(rank_name((int)$rank['rank'])) ?></span></h1>
    <a class="btn" href="players.php">Svi igraci</a>
</div>

<div class="grid">
    <div class="card">
        <div class="label">ELO rating</div>
        <div class="value"><?= number_format((float)$rank['elorank'], 1) ?></div>
        <div class="sub"><?= h(rank_name((int)$rank['rank'])) ?></div>
    </div>
    <div class="card">
        <div class="label">Level / XP</div>
        <div class="value"><?= (int)$rank['level'] ?></div>
        <div class="sub"><?= (int)$rank['xp'] ?> XP</div>
    </div>
    <div class="card">
        <div class="label">Stanje (EUR)</div>
        <div class="value"><?= number_format((float)($money['money'] ?? 0), 2) ?> &euro;</div>
        <div class="sub">CS:GO mod ekonomija</div>
    </div>
    <div class="card">
        <div class="label">Ukupno killova</div>
        <div class="value"><?= (int)$rank['kills'] ?></div>
        <div class="sub">Vreme na serveru: <?= h(fmt_duration((int)$rank['time'])) ?></div>
    </div>
</div>

<h2>Match statistika (samo racunati mecevi)</h2>
<div class="grid">
    <div class="card"><div class="label">Meceva</div><div class="value"><?= $matchesPlayed ?></div><div class="sub"><?= (int)($agg['wins'] ?? 0) ?> pobeda</div></div>
    <div class="card"><div class="label">K / D</div><div class="value"><?= $totalKills ?> / <?= $totalDeaths ?></div><div class="sub">K/D <?= number_format($kd, 2) ?></div></div>
    <div class="card"><div class="label">ADR</div><div class="value"><?= number_format($adr, 1) ?></div><div class="sub"><?= $totalRounds ?> rundi</div></div>
    <div class="card"><div class="label">Headshot %</div><div class="value"><?= number_format($hsPct, 1) ?>%</div><div class="sub"><?= $totalHS ?> HS killova</div></div>
    <div class="card"><div class="label">MVP</div><div class="value"><?= (int)($agg['mvp'] ?? 0) ?></div><div class="sub">najbolji u mecu</div></div>
</div>

<h2>Poslednji mecevi</h2>
<?php if (!$history): ?>
    <p class="muted">Nema zabelezenih meceva za ovog igraca.</p>
<?php else: ?>
<table>
    <tr><th>#</th><th>Datum</th><th>Mapa</th><th>Rezim</th><th class="num">Rezultat</th><th>Tim</th><th class="num">K/D</th><th class="num">ADR</th><th class="num">HS%</th><th>Ishod</th><th class="num">ELO</th></tr>
    <?php foreach ($history as $m):
        $pr = max(1, (int)$m['prows']);
        $mAdr = ((int)$m['damage']) / $pr;
        $mHs = ((int)$m['kills']) > 0 ? ((int)$m['hs'] * 100 / (int)$m['kills']) : 0;
        $delta = (float)$m['elo_after'] - (float)$m['elo_before'];
        $teamLabel = ((int)$m['team'] === 1) ? 'T' : (((int)$m['team'] === 2) ? 'CT' : 'SPEC');
    ?>
    <tr>
        <td><a href="match.php?id=<?= (int)$m['id'] ?>">#<?= (int)$m['id'] ?></a></td>
        <td><?= h(fmt_time((int)$m['created'])) ?></td>
        <td><?= h($m['map']) ?></td>
        <td><?= h(mode_name((int)$m['mode'])) ?></td>
        <td class="num"><?= (int)$m['score_t'] ?> : <?= (int)$m['score_ct'] ?></td>
        <td><?= h($teamLabel) ?></td>
        <td class="num"><?= (int)$m['kills'] ?> / <?= (int)$m['deaths'] ?></td>
        <td class="num"><?= number_format($mAdr, 1) ?></td>
        <td class="num"><?= (int)$mHs ?>%</td>
        <td><?= ((int)$m['won'] === 1) ? '<span class="badge win">WIN</span>' : '<span class="badge loss">LOSS</span>' ?><?= ((int)$m['mvp'] === 1) ? ' <span class="badge mvp">MVP</span>' : '' ?></td>
        <td class="num <?= $delta >= 0 ? 'pos' : 'neg' ?>"><?= ($delta >= 0 ? '+' : '') . number_format($delta, 1) ?></td>
    </tr>
    <?php endforeach; ?>
</table>
<?php endif; ?>

<h2>Inventar skinova (<?= count($skins) ?>)</h2>
<?php if (!$skins): ?>
    <p class="muted">Nema skinova u inventaru.</p>
<?php else: ?>
<table>
    <tr><th>Oruzje</th><th>Skin</th><th class="num">Kopije</th></tr>
    <?php foreach ($skins as $s): ?>
    <tr><td><?= h($s['weapon']) ?></td><td><?= h($s['skin']) ?></td><td class="num"><?= (int)$s['count'] ?></td></tr>
    <?php endforeach; ?>
</table>
<?php endif; ?>

<?php if ($punishments): ?>
<h2>Istorija kazni</h2>
<table>
    <tr><th>Datum</th><th>Akcija</th><th>Admin</th><th>Razlog</th><th class="num">Minuta</th></tr>
    <?php foreach ($punishments as $p): ?>
    <tr>
        <td><?= h(fmt_time((int)$p['created'])) ?></td>
        <td><?= h($p['action']) ?></td>
        <td><?= h($p['admin_name']) ?></td>
        <td><?= h($p['reason']) ?></td>
        <td class="num"><?= (int)$p['minutes'] ?></td>
    </tr>
    <?php endforeach; ?>
</table>
<?php endif; ?>
<?php page_footer(); ?>
