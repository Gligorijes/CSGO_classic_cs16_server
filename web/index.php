<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$c = cfg();
$status = a2s_info();

$top = fetch_all($db,
    "SELECT r.steamid, r.name, r.elorank, r.kills, r.time, COALESCE(l.level, 1) AS level
     FROM csgo_ranks r
     LEFT JOIN csgo_levels l ON l.steamid = r.steamid
     ORDER BY r.elorank DESC, r.kills DESC
     LIMIT 10"
);

$matches = fetch_all($db,
    "SELECT id, `map`, mode, score_t, score_ct, rounds, duration, created
     FROM csgo_matches ORDER BY id DESC LIMIT 8"
);

$totalPlayers = fetch_one($db, "SELECT COUNT(*) AS c FROM csgo_ranks WHERE kills > 0");
$totalMatches = fetch_one($db, "SELECT COUNT(*) AS c FROM csgo_matches");

page_header('Pregled');
?>
<h1>Pregled servera</h1>

<div class="grid">
    <div class="card">
        <div class="label">Server status</div>
        <?php if ($status): ?>
            <div class="value status-online">ONLINE</div>
            <div class="sub"><?= h($status['name']) ?></div>
            <div class="sub">Mapa: <strong><?= h($status['map']) ?></strong> &middot; Igraca: <strong><?= (int)$status['players'] ?>/<?= (int)$status['maxplayers'] ?></strong><?php if ($status['bots'] > 0): ?> (<?= (int)$status['bots'] ?> botova)<?php endif; ?></div>
            <div class="sub">Adresa: <?= h($c['server_public_ip']) ?>:<?= (int)$c['server_port'] ?></div>
        <?php else: ?>
            <div class="value status-offline">OFFLINE / nedostupan</div>
            <div class="sub">Server nije odgovorio na A2S upit (<?= h($c['server_host']) ?>:<?= (int)$c['server_port'] ?>).</div>
        <?php endif; ?>
    </div>
    <div class="card">
        <div class="label">Registrovanih igraca</div>
        <div class="value"><?= (int)($totalPlayers['c'] ?? 0) ?></div>
        <div class="sub">igraca sa zabelezenim killovima</div>
    </div>
    <div class="card">
        <div class="label">Odigranih meceva</div>
        <div class="value"><?= (int)($totalMatches['c'] ?? 0) ?></div>
        <div class="sub">Klasika / Mix / Retakes</div>
    </div>
</div>

<h2>Top 10 ELO</h2>
<?php if (!$top): ?>
    <p class="muted">Jos nema igraca u bazi.</p>
<?php else: ?>
<table>
    <tr><th>#</th><th>Igrac</th><th>Rank</th><th class="num">ELO</th><th class="num">Level</th><th class="num">Killovi</th><th class="num">Vreme</th></tr>
    <?php foreach ($top as $i => $r): ?>
    <tr>
        <td><?= $i + 1 ?></td>
        <td><a href="player.php?steamid=<?= urlencode($r['steamid']) ?>"><?= h($r['name']) ?></a></td>
        <td><?= h(rank_name((int)$r['rank'])) ?></td>
        <td class="num"><?= number_format((float)$r['elorank'], 1) ?></td>
        <td class="num"><?= (int)$r['level'] ?></td>
        <td class="num"><?= (int)$r['kills'] ?></td>
        <td class="num"><?= h(fmt_duration((int)$r['time'])) ?></td>
    </tr>
    <?php endforeach; ?>
</table>
<?php endif; ?>

<h2>Poslednji mecevi</h2>
<?php if (!$matches): ?>
    <p class="muted">Jos nema zabelezenih meceva. Odigrajte mapu (Klasika/Mix/Retakes) da bi se mec upisao.</p>
<?php else: ?>
<table>
    <tr><th>#</th><th>Datum</th><th>Mapa</th><th>Rezim</th><th class="num">Rezultat</th><th class="num">Runde</th><th class="num">Trajanje</th></tr>
    <?php foreach ($matches as $m): ?>
    <tr>
        <td><a href="match.php?id=<?= (int)$m['id'] ?>">#<?= (int)$m['id'] ?></a></td>
        <td><?= h(fmt_time((int)$m['created'])) ?></td>
        <td><?= h($m['map']) ?></td>
        <td><?= h(mode_name((int)$m['mode'])) ?></td>
        <td class="num"><strong><?= (int)$m['score_t'] ?> : <?= (int)$m['score_ct'] ?></strong></td>
        <td class="num"><?= (int)$m['rounds'] ?></td>
        <td class="num"><?= h(fmt_duration((int)$m['duration'])) ?></td>
    </tr>
    <?php endforeach; ?>
</table>
<?php endif; ?>
<?php page_footer(); ?>
