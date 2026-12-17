<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$perPage = 30;
$page = max(1, (int)($_GET['page'] ?? 1));
$offset = ($page - 1) * $perPage;

$totalRow = fetch_one($db, "SELECT COUNT(*) AS c FROM csgo_matches");
$total = (int)($totalRow['c'] ?? 0);
$pages = max(1, (int)ceil($total / $perPage));

$matches = fetch_all($db,
    "SELECT id, `map`, mode, score_t, score_ct, rounds, duration, created
     FROM csgo_matches ORDER BY id DESC LIMIT ? OFFSET ?",
    'ii', [$perPage, $offset]
);

page_header('Mecevi');
?>
<div class="page-title">
    <h1>Mecevi <span class="muted" style="font-size:14px">(<?= $total ?>)</span></h1>
</div>

<?php if (!$matches): ?>
    <p class="muted">Jos nema zabelezenih meceva.</p>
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

<div class="pagination">
    <?php if ($page > 1): ?><a href="matches.php?page=<?= $page - 1 ?>">&laquo; Prethodna</a><?php endif; ?>
    <span><?= $page ?> / <?= $pages ?></span>
    <?php if ($page < $pages): ?><a href="matches.php?page=<?= $page + 1 ?>">Sledeca &raquo;</a><?php endif; ?>
</div>
<?php endif; ?>
<?php page_footer(); ?>
