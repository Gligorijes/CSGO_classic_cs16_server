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

page_header('Igrači', 'players');
?>
<div class="page-head">
    <div>
        <h1>Igrači</h1>
        <p>Pronađi igrača po imenu ili SteamID-u. Prikazano je do 100 rezultata, sortirano po ELO rejtingu.</p>
    </div>
    <form class="search-form" method="get" action="players.php">
        <input type="text" name="q" placeholder="Ime ili SteamID..." value="<?= h($q) ?>" autocomplete="off">
        <button type="submit">Traži</button>
        <?php if ($q !== ''): ?><a class="btn btn-ghost" href="players.php">Očisti</a><?php endif; ?>
    </form>
</div>

<?php if (!$rows): ?>
    <div class="empty-state">
        <h3>Nema rezultata</h3>
        <p>Nijedan igrač ne odgovara pretrazi <?= $q !== '' ? '<strong>' . h($q) . '</strong>' : '' ?>.</p>
    </div>
<?php else: ?>
<div class="table-wrap">
    <table>
        <thead>
        <tr><th>#</th><th>Igrač</th><th>SteamID</th><th>Rank</th><th class="num">ELO</th><th class="num">Level</th><th class="num">Killovi</th><th class="num">Vreme</th></tr>
        </thead>
        <tbody>
        <?php foreach ($rows as $i => $r): ?>
            <tr>
                <td class="muted"><?= $i + 1 ?></td>
                <td>
                    <a class="name-cell" href="player.php?steamid=<?= urlencode($r['steamid']) ?>">
                        <span class="avatar avatar-sm <?= $i < 3 ? 'orange' : '' ?>"><?= h(player_initials($r['name'])) ?></span>
                        <span><?= h($r['name']) ?></span>
                    </a>
                </td>
                <td class="mono-cell"><?= h($r['steamid']) ?></td>
                <td><span class="badge"><?= h(rank_name((int)$r['rank'])) ?></span></td>
                <td class="num"><strong><?= number_format((float)$r['elorank'], 1) ?></strong></td>
                <td class="num"><?= (int)$r['level'] ?></td>
                <td class="num"><?= (int)$r['kills'] ?></td>
                <td class="num"><?= h(fmt_duration((int)$r['time'])) ?></td>
            </tr>
        <?php endforeach; ?>
        </tbody>
    </table>
</div>
<?php endif; ?>
<?php page_footer(); ?>
