<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$id = (int)($_GET['id'] ?? 0);
if ($id <= 0) {
    page_error('Klan nije izabran', 'Nedostaje parametar id.', 'clans');
}
$clan = fetch_one($db, "SELECT * FROM csgo_clans WHERE id = ? LIMIT 1", 'i', [$id]);
if (!$clan) {
    page_error('Klan nije nađen', 'Ne postoji klan sa ID ' . $id . '.', 'clans');
}

$members = fetch_all($db,
    "SELECT m.name, m.steamid, m.flag, m.deposit, m.withdraw,
            COALESCE(r.rank, 0) AS rank, COALESCE(r.elorank, 0) AS elorank, COALESCE(r.time, 0) AS time,
            COALESCE(l.level, 1) AS level, r.name AS rank_name_current
     FROM csgo_clans_members m
     LEFT JOIN csgo_ranks r ON r.steamid = m.steamid
     LEFT JOIN csgo_levels l ON l.steamid = m.steamid
     WHERE m.clan = ? AND m.flag > 0
     ORDER BY m.flag DESC, r.elorank DESC, m.name ASC",
    'i', [$id]
);
$wars = fetch_all($db,
    "SELECT w.*, c1.name AS clan1_name, c2.name AS clan2_name
     FROM csgo_clans_wars w
     LEFT JOIN csgo_clans c1 ON c1.id = w.clan
     LEFT JOIN csgo_clans c2 ON c2.id = w.clan2
     WHERE w.clan = ? OR w.clan2 = ?
     ORDER BY w.started ASC, w.id DESC",
    'ii', [$id, $id]
);
$activeWars = 0; $totalMembers = 0; $totalDeposit = 0; $totalWithdraw = 0;
foreach ($members as $m) {
    $totalMembers++;
    $totalDeposit += (float)$m['deposit'];
    $totalWithdraw += (float)$m['withdraw'];
}
foreach ($wars as $w) if ((int)$w['started'] === 1) $activeWars++;
$membersCount = max((int)$clan['members'], $totalMembers);

page_header('Klan ' . $clan['name'], 'clans');
?>
<div class="page-head">
    <div>
        <h1>🛡 <?= h($clan['name']) ?> <span class="badge blue">Level <?= (int)$clan['level'] ?></span></h1>
        <p>Klan ID #<?= (int)$clan['id'] ?> · progres klanskih ratova se automatski beleži iz killova u igri.</p>
    </div>
    <div class="row">
        <a class="btn btn-ghost" href="clans.php">← Svi klanovi</a>
    </div>
</div>

<div class="grid" style="margin-bottom:18px">
    <div class="card stat-card accent"><div class="label">Banka klana</div><div class="value"><?= number_format((float)$clan['money'], 2) ?> €</div><div class="sub">uplate: <?= number_format($totalDeposit, 2) ?> € · isplate: <?= number_format($totalWithdraw, 2) ?> €</div></div>
    <div class="card stat-card blue"><div class="label">Članovi</div><div class="value"><?= $membersCount ?></div><div class="sub">evidentiranih članova</div></div>
    <div class="card stat-card green"><div class="label">Killovi klana</div><div class="value"><?= (int)$clan['kills'] ?></div><div class="sub">pobede u ratovima: <?= (int)$clan['wins'] ?></div></div>
    <div class="card stat-card"><div class="label">Aktivni ratovi</div><div class="value"><?= $activeWars ?></div><div class="sub">ukupno zapisa: <?= count($wars) ?></div></div>
</div>

<h2>Članovi klana</h2>
<?php if (!$members): ?>
    <div class="empty-state"><p>Klan trenutno nema evidentiranih članova.</p></div>
<?php else: ?>
<div class="table-wrap">
    <table>
        <thead>
        <tr><th>Igrač</th><th>Uloga</th><th class="num">ELO</th><th class="num">Level</th><th>Rank</th><th class="num">Vreme</th><th class="num">Uplate</th><th class="num">Isplate</th></tr>
        </thead>
        <tbody>
        <?php foreach ($members as $m):
            $displayName = (string)(($m['rank_name_current'] ?? '') !== '' ? $m['rank_name_current'] : $m['name']);
            ?>
            <tr>
                <td>
                    <a class="name-cell" href="player.php?steamid=<?= urlencode($m['steamid']) ?>">
                        <span class="avatar avatar-sm"><?= h(player_initials($displayName)) ?></span>
                        <span><?= h($displayName) ?></span>
                    </a>
                </td>
                <td><span class="badge <?= (int)$m['flag'] === 3 ? 'mvp' : ((int)$m['flag'] === 2 ? 'blue' : '') ?>"><?= h(role_name((int)$m['flag'])) ?></span></td>
                <td class="num"><?= number_format((float)$m['elorank'], 1) ?></td>
                <td class="num"><?= (int)$m['level'] ?></td>
                <td><span class="badge"><?= h(rank_name((int)$m['rank'])) ?></span></td>
                <td class="num"><?= h(fmt_duration((int)$m['time'])) ?></td>
                <td class="num"><?= number_format((float)$m['deposit'], 2) ?> €</td>
                <td class="num"><?= number_format((float)$m['withdraw'], 2) ?> €</td>
            </tr>
        <?php endforeach; ?>
        </tbody>
    </table>
</div>
<?php endif; ?>

<h2>Klan ratovi</h2>
<?php if (!$wars): ?>
    <div class="empty-state"><p>Klan trenutno nema aktivnih ni najavljenih ratova.</p></div>
<?php else: ?>
<div class="stack">
    <?php foreach ($wars as $w):
        $isClan1 = (int)$w['clan'] === $id;
        $ownName = $isClan1 ? (string)$w['clan1_name'] : (string)$w['clan2_name'];
        $enemyName = $isClan1 ? (string)$w['clan2_name'] : (string)$w['clan1_name'];
        $ownProgress = $isClan1 ? (int)$w['progress'] : (int)$w['progress2'];
        $enemyProgress = $isClan1 ? (int)$w['progress2'] : (int)$w['progress'];
        $target = max(1, (int)$w['duration']);
        $ownPct = min(100, $ownProgress * 100 / $target);
        $enemyPct = min(100, $enemyProgress * 100 / $target);
        $started = (int)$w['started'] === 1;
        ?>
        <div class="war-card">
            <div class="war-head">
                <div class="war-names"><?= h($ownName) ?> <span class="muted">vs</span> <?= h($enemyName) ?></div>
                <div class="row">
                    <span class="badge <?= $started ? 'mvp' : 'blue' ?>"><?= $started ? '⚔ Rat u toku' : 'Čeka prihvatanje' ?></span>
                    <span class="badge">Cilj: <?= $target ?> killova</span>
                    <span class="badge">Nagrada: <?= (int)$w['reward'] ?> €</span>
                    <?php if ((int)$w['started'] === 0 && (int)$w['clan'] !== $id): ?>
                        <span class="badge purple">Tvoj klan treba da prihvati/odbije</span>
                    <?php endif; ?>
                </div>
            </div>
            <?php if ($started): ?>
            <div class="war-progress">
                <div class="war-side">
                    <div class="small"><span><?= h($ownName) ?></span><strong><?= $ownProgress ?> / <?= $target ?></strong></div>
                    <div class="progress"><span style="width: <?= number_format($ownPct, 1) ?>%"></span></div>
                </div>
                <div class="war-side">
                    <div class="small"><span><?= h($enemyName) ?></span><strong><?= $enemyProgress ?> / <?= $target ?></strong></div>
                    <div class="progress blue"><span style="width: <?= number_format($enemyPct, 1) ?>%"></span></div>
                </div>
            </div>
            <?php else: ?>
                <div class="small muted">Rat još nije počeo. Kada protivnički klan prihvati objavu, iz obe banke se izdvaja pola nagrade (<?= number_format((int)$w['reward'] / 2, 2) ?> €), a pobednik osvaja celu nagradu.</div>
            <?php endif; ?>
        </div>
    <?php endforeach; ?>
</div>
<?php endif; ?>
<?php page_footer(); ?>
