<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$q = trim((string)($_GET['q'] ?? ''));
$sort = (string)($_GET['sort'] ?? 'level');
$sorts = [
    'level' => 'c.level DESC, c.kills DESC, c.money DESC',
    'kills' => 'c.kills DESC, c.level DESC',
    'wins' => 'c.wins DESC, c.kills DESC',
    'money' => 'c.money DESC, c.level DESC',
    'members' => 'sort_members DESC, c.level DESC',
];
if (!isset($sorts[$sort])) $sort = 'level';
$orderSql = $sorts[$sort];

$where = '';
$types = '';
$params = [];
if ($q !== '') {
    $where = 'WHERE c.name LIKE ?';
    $types = 's';
    $params = ['%' . $q . '%'];
}

$clans = fetch_all($db,
    "SELECT c.*,
            (SELECT COUNT(*) FROM csgo_clans_members m WHERE m.clan = c.id AND m.flag > 0) AS sort_members,
            (SELECT COUNT(*) FROM csgo_clans_wars w WHERE (w.clan = c.id OR w.clan2 = c.id) AND w.started = 1) AS active_wars
     FROM csgo_clans c
     $where
     ORDER BY $orderSql
     LIMIT 200",
    $types, $params
);

$totalClans = (int)(db_scalar($db, "SELECT COUNT(*) FROM csgo_clans") ?? 0);
$activeWars = (int)(db_scalar($db, "SELECT COUNT(*) FROM csgo_clans_wars WHERE started = 1") ?? 0);
$totalBank = (float)(db_scalar($db, "SELECT COALESCE(SUM(money), 0) FROM csgo_clans") ?? 0);

page_header('Klanovi', 'clans');
?>
<div class="page-head">
    <div>
        <h1>Klanovi</h1>
        <p>Lista klanova, nivo, banka, članovi i aktivni ratovi. Klikni na klan za detalje i statistiku.</p>
    </div>
    <form class="search-form" method="get" action="clans.php">
        <input type="text" name="q" placeholder="Traži klan..." value="<?= h($q) ?>" autocomplete="off">
        <select name="sort" data-autosubmit>
            <option value="level" <?= $sort === 'level' ? 'selected' : '' ?>>Sort: Nivo</option>
            <option value="kills" <?= $sort === 'kills' ? 'selected' : '' ?>>Sort: Killovi</option>
            <option value="wins" <?= $sort === 'wins' ? 'selected' : '' ?>>Sort: Pobede u ratovima</option>
            <option value="money" <?= $sort === 'money' ? 'selected' : '' ?>>Sort: Banka</option>
            <option value="members" <?= $sort === 'members' ? 'selected' : '' ?>>Sort: Članovi</option>
        </select>
        <button type="submit">Traži</button>
        <?php if ($q !== ''): ?><a class="btn btn-ghost" href="clans.php">Očisti</a><?php endif; ?>
    </form>
</div>

<div class="grid" style="margin-bottom:18px">
    <div class="card stat-card accent"><div class="label">Ukupno klanova</div><div class="value"><?= $totalClans ?></div><div class="sub">registrovanih u bazi</div></div>
    <div class="card stat-card blue"><div class="label">Aktivni ratovi</div><div class="value"><?= $activeWars ?></div><div class="sub">trenutno u toku</div></div>
    <div class="card stat-card green"><div class="label">Ukupno u bankama</div><div class="value"><?= number_format($totalBank, 2) ?> €</div><div class="sub">zbir svih klanova</div></div>
</div>

<?php if (!$clans): ?>
    <div class="empty-state">
        <h3>Nema klanova</h3>
        <p><?= $q !== '' ? 'Nijedan klan ne odgovara pretrazi.' : 'Još nema registrovanih klanova. U igri ukucaj /clan da osnuješ ili se prijaviš u klan.' ?></p>
    </div>
<?php else: ?>
<div class="clan-grid">
    <?php foreach ($clans as $c):
        $members = max((int)$c['members'], (int)$c['sort_members']);
        ?>
        <a class="clan-card" href="clan.php?id=<?= (int)$c['id'] ?>">
            <div class="row" style="justify-content:space-between">
                <span class="clan-name"><?= h($c['name']) ?></span>
                <span class="badge blue">Level <?= (int)$c['level'] ?></span>
            </div>
            <div class="clan-meta">
                <span>Članovi: <strong><?= $members ?></strong></span>
                <span>Banka: <strong><?= number_format((float)$c['money'], 2) ?> €</strong></span>
            </div>
            <div class="clan-stats">
                <span>Killovi: <b><?= (int)$c['kills'] ?></b></span>
                <span>Pobede: <b><?= (int)$c['wins'] ?></b></span>
                <?php if ((int)$c['active_wars'] > 0): ?><span class="badge mvp">⚔ <?= (int)$c['active_wars'] ?> rat</span><?php endif; ?>
            </div>
        </a>
    <?php endforeach; ?>
</div>
<?php endif; ?>
<?php page_footer(); ?>
