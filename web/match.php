<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$id = (int)($_GET['id'] ?? 0);
if ($id <= 0) {
    page_error('Meč nije izabran', 'Nedostaje parametar id.', 'matches');
}

$match = fetch_one($db, "SELECT * FROM csgo_matches WHERE id = ? LIMIT 1", 'i', [$id]);
if (!$match) {
    page_error('Meč nije nađen', 'Ne postoji meč sa brojem #' . $id . '.', 'matches');
}

$players = fetch_all($db,
    "SELECT p.*, r.rank AS current_rank, r.elorank AS current_elo
     FROM csgo_match_players p
     LEFT JOIN csgo_ranks r ON r.steamid = p.steamid
     WHERE p.match_id = ?
     ORDER BY p.kills DESC, p.deaths ASC, p.damage DESC",
    'i', [$id]
);

$scoreT = (int)$match['score_t'];
$scoreCT = (int)$match['score_ct'];
$draw = $scoreT === $scoreCT;
$winnerT = $scoreT > $scoreCT;
$winnerLabel = $draw ? 'Nerešeno' : ($winnerT ? 'Terroristi' : 'Counter-Terroristi');
$winnerClass = $draw ? '' : ($winnerT ? 'team-t' : 'team-ct');

page_header('Meč #' . $id, 'matches');
?>
<div class="page-head">
    <div>
        <h1>Meč #<?= (int)$match['id'] ?> <span class="muted">· <?= h($match['map']) ?></span></h1>
        <p><?= h(fmt_time((int)$match['created'])) ?> · <span class="badge mode-<?= h(mode_class((int)$match['mode'])) ?>"><?= h(mode_name((int)$match['mode'])) ?></span></p>
    </div>
    <a class="btn btn-ghost" href="matches.php">← Svi mečevi</a>
</div>

<div class="grid" style="margin-bottom:18px">
    <div class="card stat-card">
        <div class="label">Rezultat</div>
        <div class="score-big"><span class="t">T <?= $scoreT ?></span> : <span class="ct"><?= $scoreCT ?> CT</span></div>
        <div class="sub">Pobednik: <strong class="<?= h($winnerClass) ?>"><?= h($winnerLabel) ?></strong></div>
    </div>
    <div class="card stat-card blue">
        <div class="label">Trajanje</div>
        <div class="value"><?= h(fmt_duration((int)$match['duration'])) ?></div>
        <div class="sub"><?= (int)$match['rounds'] ?> odigranih rundi</div>
    </div>
    <div class="card stat-card green">
        <div class="label">Igrača u meču</div>
        <div class="value"><?= count($players) ?></div>
        <div class="sub">samo igrači koji su odigrali runde</div>
    </div>
</div>

<h2>Rezultati igrača</h2>
<?php if (!$players): ?>
    <div class="empty-state"><p>Nema zabeleženih igrača za ovaj meč.</p></div>
<?php else: ?>
<div class="table-wrap">
    <table>
        <thead>
        <tr>
            <th>Igrač</th><th>Tim</th><th class="num">K</th><th class="num">D</th><th class="num">K/D</th>
            <th class="num">ADR</th><th class="num">HS %</th><th class="num">Runde</th><th>Ishod</th><th class="num">ELO promena</th>
        </tr>
        </thead>
        <tbody>
        <?php foreach ($players as $p):
            $rounds = max(1, (int)$p['rounds']);
            $adr = ((int)$p['damage']) / $rounds;
            $hsPct = ((int)$p['kills']) > 0 ? ((int)$p['hs'] * 100 / (int)$p['kills']) : 0;
            $kd = ((int)$p['deaths']) > 0 ? ((int)$p['kills'] / (int)$p['deaths']) : (float)(int)$p['kills'];
            $delta = (float)$p['elo_after'] - (float)$p['elo_before'];
            ?>
            <tr>
                <td>
                    <a class="name-cell" href="player.php?steamid=<?= urlencode($p['steamid']) ?>">
                        <span class="avatar avatar-sm"><?= h(player_initials($p['name'])) ?></span>
                        <span><?= h($p['name']) ?></span>
                    </a>
                    <?php if ((int)$p['mvp'] === 1): ?> <span class="badge mvp">MVP</span><?php endif; ?>
                </td>
                <td><span class="<?= h(team_class((int)$p['team'])) ?>"><?= h(team_label((int)$p['team'])) ?></span></td>
                <td class="num"><?= (int)$p['kills'] ?></td>
                <td class="num"><?= (int)$p['deaths'] ?></td>
                <td class="num"><?= number_format($kd, 2) ?></td>
                <td class="num"><?= number_format($adr, 1) ?></td>
                <td class="num"><?= (int)$hsPct ?>%</td>
                <td class="num"><?= (int)$p['rounds'] ?></td>
                <td><?= ((int)$p['won'] === 1) ? '<span class="badge win">WIN</span>' : '<span class="badge loss">LOSS</span>' ?></td>
                <td class="num <?= $delta >= 0 ? 'pos' : 'neg' ?>"><?= ($delta >= 0 ? '+' : '') . number_format($delta, 1) ?></td>
            </tr>
        <?php endforeach; ?>
        </tbody>
    </table>
</div>
<?php endif; ?>

<div style="margin-top:16px"><a class="btn btn-ghost" href="matches.php">← Svi mečevi</a></div>
<?php page_footer(); ?>
