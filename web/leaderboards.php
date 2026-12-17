<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$tabs = [
    'elo' => 'ELO',
    'kills' => 'Killovi',
    'adr' => 'ADR',
    'hs' => 'Headshot %',
    'mvp' => 'MVP',
    'time' => 'Vreme',
    'streak' => 'Niz pobeda',
];
$tab = (string)($_GET['tab'] ?? 'elo');
if (!isset($tabs[$tab])) $tab = 'elo';

$columns = [];
$rows = [];
$subtitle = '';

$mk_row = static function (array $r, array $cells): array {
    return [
        'steamid' => (string)$r['steamid'],
        'name' => (string)$r['name'],
        'rank' => (int)($r['rank'] ?? 0),
        'elo' => (float)($r['elorank'] ?? 0),
        'level' => (int)($r['level'] ?? 1),
        'cells' => $cells,
    ];
};

if (in_array($tab, ['elo', 'kills', 'time'], true)) {
    $order = $tab === 'kills' ? 'r.kills DESC, r.elorank DESC' : ($tab === 'time' ? 'r.time DESC, r.kills DESC' : 'r.elorank DESC, r.kills DESC');
    $data = fetch_all($db,
        "SELECT r.steamid, r.name, r.rank, r.elorank, r.kills, r.time, COALESCE(l.level, 1) AS level
         FROM csgo_ranks r
         LEFT JOIN csgo_levels l ON l.steamid = r.steamid
         WHERE r.name <> ''
         ORDER BY $order LIMIT 50"
    );
    foreach ($data as $r) {
        if ($tab === 'elo') {
            $columns = [['ELO', 'num'], ['Killovi', 'num'], ['Vreme', 'num']];
            $cells = [
                ['html' => '<strong>' . number_format((float)$r['elorank'], 1) . '</strong>', 'class' => 'num pos'],
                ['html' => (string)(int)$r['kills'], 'class' => 'num'],
                ['html' => h(fmt_duration((int)$r['time'])), 'class' => 'num'],
            ];
            $subtitle = 'Igrači rangirani po CS:GO ELO rejtingu.';
        } elseif ($tab === 'kills') {
            $columns = [['Killovi', 'num'], ['ELO', 'num'], ['Vreme', 'num']];
            $cells = [
                ['html' => '<strong>' . (int)$r['kills'] . '</strong>', 'class' => 'num pos'],
                ['html' => number_format((float)$r['elorank'], 1), 'class' => 'num'],
                ['html' => h(fmt_duration((int)$r['time'])), 'class' => 'num'],
            ];
            $subtitle = 'Ukupni killovi zabeleženi kroz ceo CS:GO mod (uključuje nagrađene killove van mečeva).';
        } else {
            $columns = [['Vreme', 'num'], ['Killovi', 'num'], ['ELO', 'num']];
            $cells = [
                ['html' => '<strong>' . h(fmt_duration((int)$r['time'])) . '</strong>', 'class' => 'num pos'],
                ['html' => (string)(int)$r['kills'], 'class' => 'num'],
                ['html' => number_format((float)$r['elorank'], 1), 'class' => 'num'],
            ];
            $subtitle = 'Ukupno vreme provedeno na serveru.';
        }
        $rows[] = $mk_row($r, $cells);
    }
} elseif (in_array($tab, ['adr', 'hs', 'mvp'], true)) {
    $base = "SELECT p.steamid,
                    COALESCE(NULLIF(r.name, ''), p.name) AS name,
                    COALESCE(r.rank, 0) AS rank,
                    COALESCE(r.elorank, 0) AS elorank,
                    COALESCE(l.level, 1) AS level,
                    p.matches, p.kills, p.deaths, p.damage, p.rounds, p.hs, p.mvps, p.wins
             FROM (
                 SELECT steamid, MAX(name) AS name, COUNT(*) AS matches,
                        SUM(kills) AS kills, SUM(deaths) AS deaths, SUM(damage) AS damage,
                        SUM(rounds) AS rounds, SUM(hs) AS hs, SUM(mvp) AS mvps, SUM(won) AS wins
                 FROM csgo_match_players
                 GROUP BY steamid
             ) p
             LEFT JOIN csgo_ranks r ON r.steamid = p.steamid
             LEFT JOIN csgo_levels l ON l.steamid = p.steamid";
    if ($tab === 'adr') {
        $data = fetch_all($db, $base . " WHERE p.rounds > 0 ORDER BY (p.damage / p.rounds) DESC, p.rounds DESC LIMIT 50");
        $columns = [['ADR', 'num'], ['Runde', 'num'], ['Mečevi', 'num'], ['K/D', 'num']];
        $subtitle = 'Prosečna šteta po rundi (samo računati mečevi).';
    } elseif ($tab === 'hs') {
        $data = fetch_all($db, $base . " WHERE p.kills >= 10 ORDER BY (p.hs / p.kills) DESC, p.kills DESC LIMIT 50");
        $columns = [['HS %', 'num'], ['HS killovi', 'num'], ['Killovi', 'num'], ['Mečevi', 'num']];
        $subtitle = 'Procenat headshot killova (minimum 10 killova u mečevima).';
    } else {
        $data = fetch_all($db, $base . " WHERE p.mvps > 0 ORDER BY p.mvps DESC, p.matches DESC LIMIT 50");
        $columns = [['MVP', 'num'], ['Mečevi', 'num'], ['Win %', 'num'], ['ELO', 'num']];
        $subtitle = 'Broj osvojenih MVP nagrada u mečevima.';
    }
    foreach ($data as $r) {
        $rounds = (int)$r['rounds'];
        $kills = (int)$r['kills'];
        $deaths = (int)$r['deaths'];
        $matches = (int)$r['matches'];
        $wins = (int)$r['wins'];
        if ($tab === 'adr') {
            $adr = $rounds > 0 ? ((int)$r['damage'] / $rounds) : 0;
            $kd = $deaths > 0 ? ($kills / $deaths) : (float)$kills;
            $cells = [
                ['html' => '<strong>' . number_format($adr, 1) . '</strong>', 'class' => 'num pos'],
                ['html' => (string)$rounds, 'class' => 'num'],
                ['html' => (string)$matches, 'class' => 'num'],
                ['html' => number_format($kd, 2), 'class' => 'num'],
            ];
        } elseif ($tab === 'hs') {
            $hsPct = $kills > 0 ? ((int)$r['hs'] * 100 / $kills) : 0;
            $cells = [
                ['html' => '<strong>' . number_format($hsPct, 1) . '%</strong>', 'class' => 'num pos'],
                ['html' => (string)(int)$r['hs'], 'class' => 'num'],
                ['html' => (string)$kills, 'class' => 'num'],
                ['html' => (string)$matches, 'class' => 'num'],
            ];
        } else {
            $wr = $matches > 0 ? ($wins * 100 / $matches) : 0;
            $cells = [
                ['html' => '<strong>' . (int)$r['mvps'] . '</strong>', 'class' => 'num pos'],
                ['html' => (string)$matches, 'class' => 'num'],
                ['html' => number_format($wr, 1) . '%', 'class' => 'num'],
                ['html' => number_format((float)$r['elorank'], 1), 'class' => 'num'],
            ];
        }
        $rows[] = $mk_row($r, $cells);
    }
} elseif ($tab === 'streak') {
    $data = fetch_all($db,
        "SELECT p.steamid, p.won, p.name AS pname, r.name AS rname, r.rank, r.elorank, COALESCE(l.level, 1) AS level
         FROM csgo_match_players p
         JOIN csgo_matches m ON m.id = p.match_id
         LEFT JOIN csgo_ranks r ON r.steamid = p.steamid
         LEFT JOIN csgo_levels l ON l.steamid = p.steamid
         ORDER BY p.steamid ASC, m.id ASC"
    );
    $stats = [];
    foreach ($data as $r) {
        $sid = (string)$r['steamid'];
        if (!isset($stats[$sid])) {
            $stats[$sid] = [
                'steamid' => $sid,
                'name' => (string)(($r['rname'] ?? '') !== '' ? $r['rname'] : $r['pname']),
                'rank' => (int)($r['rank'] ?? 0),
                'elorank' => (float)($r['elorank'] ?? 0),
                'level' => (int)($r['level'] ?? 1),
                'cur' => 0, 'best' => 0, 'matches' => 0,
            ];
        }
        $stats[$sid]['matches']++;
        if ((int)$r['won'] === 1) {
            $stats[$sid]['cur']++;
            if ($stats[$sid]['cur'] > $stats[$sid]['best']) $stats[$sid]['best'] = $stats[$sid]['cur'];
        } else {
            $stats[$sid]['cur'] = 0;
        }
    }
    $list = array_values(array_filter($stats, static fn($s) => $s['best'] > 0));
    usort($list, static function ($a, $b) {
        return [$b['best'], $b['cur'], $b['matches']] <=> [$a['best'], $a['cur'], $a['matches']];
    });
    $list = array_slice($list, 0, 50);
    $columns = [['Najduži niz', 'num'], ['Trenutni niz', 'num'], ['Mečevi', 'num'], ['ELO', 'num']];
    $subtitle = 'Najduži niz uzastopnih pobeda u računatim mečevima.';
    foreach ($list as $s) {
        $r = [
            'steamid' => $s['steamid'],
            'name' => $s['name'],
            'rank' => $s['rank'],
            'elorank' => $s['elorank'],
            'level' => $s['level'],
        ];
        $cells = [
            ['html' => '<strong>' . $s['best'] . '</strong>', 'class' => 'num pos'],
            ['html' => (string)$s['cur'], 'class' => 'num'],
            ['html' => (string)$s['matches'], 'class' => 'num'],
            ['html' => number_format($s['elorank'], 1), 'class' => 'num'],
        ];
        $rows[] = $mk_row($r, $cells);
    }
}

page_header('Rang liste', 'leaderboards');
?>
<div class="page-head">
    <div>
        <h1>Rang liste</h1>
        <p><?= h($subtitle) ?></p>
    </div>
</div>

<div class="tabs">
    <?php foreach ($tabs as $key => $label): ?>
        <a class="tab <?= $tab === $key ? 'active' : '' ?>" href="leaderboards.php?tab=<?= urlencode($key) ?>"><?= h($label) ?></a>
    <?php endforeach; ?>
</div>

<?php if (!$rows): ?>
    <div class="empty-state">
        <h3>Još nema podataka</h3>
        <p>Za ovu rang listu još nema dovoljno odigranih mečeva u bazi.</p>
    </div>
<?php else: ?>
<div class="table-wrap">
    <table>
        <thead>
        <tr>
            <th>#</th><th>Igrač</th><th>Rank</th><th class="num">ELO</th><th class="num">Lvl</th>
            <?php foreach ($columns as [$label, $cls]): ?><th class="<?= h($cls) ?>"><?= h($label) ?></th><?php endforeach; ?>
        </tr>
        </thead>
        <tbody>
        <?php foreach ($rows as $i => $row): ?>
            <tr>
                <td class="muted"><?= $i + 1 ?></td>
                <td>
                    <a class="name-cell" href="player.php?steamid=<?= urlencode($row['steamid']) ?>">
                        <span class="avatar avatar-sm <?= $i < 3 ? 'orange' : '' ?>"><?= h(player_initials($row['name'])) ?></span>
                        <span><?= h($row['name']) ?></span>
                    </a>
                </td>
                <td><span class="badge"><?= h(rank_name($row['rank'])) ?></span></td>
                <td class="num"><?= number_format($row['elo'], 1) ?></td>
                <td class="num"><?= $row['level'] ?></td>
                <?php foreach ($row['cells'] as $cell): ?>
                    <td class="<?= h($cell['class'] ?? '') ?>"><?= $cell['html'] ?></td>
                <?php endforeach; ?>
            </tr>
        <?php endforeach; ?>
        </tbody>
    </table>
</div>
<?php endif; ?>
<?php page_footer(); ?>
