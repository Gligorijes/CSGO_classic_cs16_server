<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$id = (int)($_GET['id'] ?? 0);

if ($id <= 0) {
    page_header('Mec');
    echo '<h1>Mec nije izabran</h1><p><a href="matches.php">Nazad na meceve</a></p>';
    page_footer();
    exit;
}

$match = fetch_one($db, "SELECT * FROM csgo_matches WHERE id = ? LIMIT 1", 'i', [$id]);

if (!$match) {
    page_header('Mec');
    echo '<h1>Mec nije nadjen</h1><p><a href="matches.php">Nazad na meceve</a></p>';
    page_footer();
    exit;
}

$players = fetch_all($db,
    "SELECT p.*, r.rank AS current_rank, r.elorank AS current_elo
     FROM csgo_match_players p
     LEFT JOIN csgo_ranks r ON r.steamid = p.steamid
     WHERE p.match_id = ?
     ORDER BY p.kills DESC, p.deaths ASC, p.damage DESC",
    'i', [$id]
);

$winnerT = ((int)$match['score_t'] > (int)$match['score_ct']);

page_header('Mec #' . $id);
?>
<div class="page-title">
    <h1>Mec #<?= (int)$match['id'] ?> &middot; <?= h($match['map']) ?></h1>
    <a class="btn" href="matches.php">Svi mecevi</a>
</div>

<div class="grid">
    <div class="card">
        <div class="label">Rezultat</div>
        <div class="value">T <?= (int)$match['score_t'] ?> : <?= (int)$match['score_ct'] ?> CT</div>
        <div class="sub">Pobednik: <strong><?= $winnerT ? 'Terroristi' : 'Counter-Terroristi' ?></strong></div>
    </div>
    <div class="card">
        <div class="label">Rezim</div>
        <div class="value"><?= h(mode_name((int)$match['mode'])) ?></div>
        <div class="sub"><?= (int)$match['rounds'] ?> rundi</div>
    </div>
    <div class="card">
        <div class="label">Datum</div>
        <div class="value" style="font-size:16px"><?= h(fmt_time((int)$match['created'])) ?></div>
        <div class="sub">Trajanje: <?= h(fmt_duration((int)$match['duration'])) ?></div>
    </div>
</div>

<h2>Rezultati igraca</h2>
<?php if (!$players): ?>
    <p class="muted">Nema zabelezenih igraca za ovaj mec.</p>
<?php else: ?>
<table>
    <tr><th>Igrac</th><th>Tim</th><th class="num">K</th><th class="num">D</th><th class="num">ADR</th><th class="num">HS%</th><th class="num">Runde</th><th>Ishod</th><th class="num">ELO promena</th></tr>
    <?php foreach ($players as $p):
        $rounds = max(1, (int)$p['rounds']);
        $adr = ((int)$p['damage']) / $rounds;
        $hsPct = ((int)$p['kills']) > 0 ? ((int)$p['hs'] * 100 / (int)$p['kills']) : 0;
        $delta = (float)$p['elo_after'] - (float)$p['elo_before'];
        $teamLabel = ((int)$p['team'] === 1) ? 'T' : (((int)$p['team'] === 2) ? 'CT' : 'SPEC');
    ?>
    <tr>
        <td><a href="player.php?steamid=<?= urlencode($p['steamid']) ?>"><?= h($p['name']) ?></a></td>
        <td><?= h($teamLabel) ?></td>
        <td class="num"><?= (int)$p['kills'] ?></td>
        <td class="num"><?= (int)$p['deaths'] ?></td>
        <td class="num"><?= number_format($adr, 1) ?></td>
        <td class="num"><?= (int)$hsPct ?>%</td>
        <td class="num"><?= (int)$p['rounds'] ?></td>
        <td>
            <?= ((int)$p['won'] === 1) ? '<span class="badge win">WIN</span>' : '<span class="badge loss">LOSS</span>' ?>
            <?= ((int)$p['mvp'] === 1) ? ' <span class="badge mvp">MVP</span>' : '' ?>
        </td>
        <td class="num <?= $delta >= 0 ? 'pos' : 'neg' ?>"><?= ($delta >= 0 ? '+' : '') . number_format($delta, 1) ?></td>
    </tr>
    <?php endforeach; ?>
</table>
<?php endif; ?>
<?php page_footer(); ?>
