<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$perPage = 25;
$page = max(1, (int)($_GET['page'] ?? 1));
$mode = isset($_GET['mode']) && $_GET['mode'] !== '' ? (int)$_GET['mode'] : null;
$mapFilter = trim((string)($_GET['map'] ?? ''));

$where = [];
$types = '';
$params = [];
if ($mode !== null && in_array($mode, [0, 1, 2], true)) {
    $where[] = 'mode = ?';
    $types .= 'i';
    $params[] = $mode;
}
if ($mapFilter !== '') {
    $where[] = '`map` = ?';
    $types .= 's';
    $params[] = $mapFilter;
}
$whereSql = $where ? (' WHERE ' . implode(' AND ', $where)) : '';

$total = (int)(db_scalar($db, "SELECT COUNT(*) FROM csgo_matches$whereSql", $types, $params) ?? 0);
$pages = max(1, (int)ceil($total / $perPage));
if ($page > $pages) $page = $pages;
$offset = ($page - 1) * $perPage;

$matches = fetch_all($db,
    "SELECT id, `map`, mode, score_t, score_ct, rounds, duration, created
     FROM csgo_matches$whereSql ORDER BY id DESC LIMIT ? OFFSET ?",
    $types . 'ii', array_merge($params, [$perPage, $offset])
);

$maps = fetch_all($db, "SELECT DISTINCT `map` FROM csgo_matches ORDER BY `map` ASC");
$qs = static function (array $overrides = []) use ($mode, $mapFilter): string {
    $q = [];
    if ($mode !== null) $q['mode'] = $mode;
    if ($mapFilter !== '') $q['map'] = $mapFilter;
    foreach ($overrides as $k => $v) {
        if ($v === null || $v === '') unset($q[$k]); else $q[$k] = $v;
    }
    return '?' . http_build_query($q);
};

page_header('Mečevi', 'matches');
?>
<div class="page-head">
    <div>
        <h1>Mečevi <span class="muted" style="font-size:14px">(<?= $total ?>)</span></h1>
        <p>Samo odigrani i računati mečevi: Klasika, Mix i Retakes (bez warmupa, noževe runde, DM-a i botova).</p>
    </div>
    <form class="search-form" method="get" action="matches.php">
        <select name="mode" data-autosubmit>
            <option value="">Svi režimi</option>
            <option value="0" <?= $mode === 0 ? 'selected' : '' ?>>Klasika / Mix</option>
            <option value="2" <?= $mode === 2 ? 'selected' : '' ?>>Retakes</option>
            <option value="1" <?= $mode === 1 ? 'selected' : '' ?>>DeathMatch</option>
        </select>
        <select name="map" data-autosubmit>
            <option value="">Sve mape</option>
            <?php foreach ($maps as $mp): ?>
                <option value="<?= h($mp['map']) ?>" <?= $mapFilter === $mp['map'] ? 'selected' : '' ?>><?= h($mp['map']) ?></option>
            <?php endforeach; ?>
        </select>
        <noscript><button type="submit">Filtriraj</button></noscript>
    </form>
</div>

<?php if (!$matches): ?>
    <div class="empty-state">
        <h3>Nema mečeva</h3>
        <p>Još nema zabeleženih mečeva za izabrane filtere.</p>
    </div>
<?php else: ?>
<div class="table-wrap">
    <table>
        <thead>
        <tr><th>#</th><th>Datum</th><th>Mapa</th><th>Režim</th><th class="num">Rezultat</th><th>Pobednik</th><th class="num">Runde</th><th class="num">Trajanje</th></tr>
        </thead>
        <tbody>
        <?php foreach ($matches as $m):
            $st = (int)$m['score_t']; $sc = (int)$m['score_ct'];
            $win = $st === $sc ? 'Nerešeno' : ($st > $sc ? 'Terroristi' : 'Counter-Terroristi');
            ?>
            <tr>
                <td><a href="match.php?id=<?= (int)$m['id'] ?>">#<?= (int)$m['id'] ?></a></td>
                <td><?= h(fmt_time((int)$m['created'])) ?></td>
                <td><a href="match.php?id=<?= (int)$m['id'] ?>"><?= h($m['map']) ?></a></td>
                <td><span class="badge mode-<?= h(mode_class((int)$m['mode'])) ?>"><?= h(mode_name((int)$m['mode'])) ?></span></td>
                <td class="num"><strong><?= $st ?> : <?= $sc ?></strong></td>
                <td><?= h($win) ?></td>
                <td class="num"><?= (int)$m['rounds'] ?></td>
                <td class="num"><?= h(fmt_duration((int)$m['duration'])) ?></td>
            </tr>
        <?php endforeach; ?>
        </tbody>
    </table>
</div>

<div class="pagination">
    <?php if ($page > 1): ?><a href="matches.php<?= h($qs(['page' => $page - 1])) ?>">&laquo; Prethodna</a><?php endif; ?>
    <span><?= $page ?> / <?= $pages ?></span>
    <?php if ($page < $pages): ?><a href="matches.php<?= h($qs(['page' => $page + 1])) ?>">Sledeća &raquo;</a><?php endif; ?>
</div>
<?php endif; ?>
<?php page_footer(); ?>
