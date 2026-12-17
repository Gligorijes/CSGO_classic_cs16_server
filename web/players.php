<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$q = trim((string)($_GET['q'] ?? ''));

if ($q !== '') {
    $like = '%' . $q . '%';
    $rows = fetch_all($db,
        "SELECT r.steamid, r.name, r.rank, r.elorank, r.kills, r.time, COALESCE(l.level, 1) AS level
         FROM csgo_ranks r
         LEFT JOIN csgo_levels l ON l.steamid = r.steamid
         WHERE r.name LIKE ? OR r.steamid LIKE ?
         ORDER BY r.elorank DESC, r.kills DESC LIMIT 100",
        'ss', [$like, $like]
    );
} else {
    $rows = fetch_all($db,
        "SELECT r.steamid, r.name, r.rank, r.elorank, r.kills, r.time, COALESCE(l.level, 1) AS level
         FROM csgo_ranks r
         LEFT JOIN csgo_levels l ON l.steamid = r.steamid
         ORDER BY r.elorank DESC, r.kills DESC LIMIT 100"
    );
}

page_header('Igraci');
?>
<div class="page-title">
    <h1>Igraci</h1>
    <form class="search" method="get" action="players.php">
        <input type="text" name="q" placeholder="Ime ili SteamID..." value="<?= h($q) ?>">
        <button type="submit">Trazi</button>
    </form>
</div>

<?php if (!$rows): ?>
    <p class="muted">Nema rezultata.</p>
<?php else: ?>
<table>
    <tr><th>#</th><th>Igrac</th><th>SteamID</th><th>Rank</th><th class="num">ELO</th><th class="num">Level</th><th class="num">Killovi</th><th class="num">Vreme</th></tr>
    <?php foreach ($rows as $i => $r): ?>
    <tr>
        <td><?= $i + 1 ?></td>
        <td><a href="player.php?steamid=<?= urlencode($r['steamid']) ?>"><?= h($r['name']) ?></a></td>
        <td class="muted"><?= h($r['steamid']) ?></td>
        <td><?= h(rank_name((int)$r['rank'])) ?></td>
        <td class="num"><?= number_format((float)$r['elorank'], 1) ?></td>
        <td class="num"><?= (int)$r['level'] ?></td>
        <td class="num"><?= (int)$r['kills'] ?></td>
        <td class="num"><?= h(fmt_duration((int)$r['time'])) ?></td>
    </tr>
    <?php endforeach; ?>
</table>
<?php endif; ?>
<?php page_footer(); ?>
