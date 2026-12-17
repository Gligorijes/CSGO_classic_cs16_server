<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$playersList = fetch_all($db,
    "SELECT steamid, name, elorank, rank, COALESCE(l.level, 1) AS level
     FROM csgo_ranks r
     LEFT JOIN csgo_levels l ON l.steamid = r.steamid
     WHERE r.name <> ''
     ORDER BY r.name ASC LIMIT 2000"
);
$a = trim((string)($_GET['a'] ?? ''));
$b = trim((string)($_GET['b'] ?? ''));

$loadPlayer = static function (string $steamid) use ($db): ?array {
    if ($steamid === '') return null;
    $rank = fetch_one($db,
        "SELECT r.*, COALESCE(l.level, 1) AS level, COALESCE(l.xp, 0) AS xp
         FROM csgo_ranks r LEFT JOIN csgo_levels l ON l.steamid = r.steamid
         WHERE r.steamid = ? LIMIT 1",
        's', [$steamid]
    );
    if (!$rank) return null;
    $money = fetch_one($db, "SELECT money FROM csgo_data WHERE steamid = ? LIMIT 1", 's', [$steamid]);
    return [
        'rank' => $rank,
        'money' => (float)($money['money'] ?? 0),
        'agg' => player_agg($db, $steamid),
        'form' => player_recent_form($db, $steamid, 10),
        'elo_series' => player_elo_series($db, $steamid, 30),
        'streak' => player_longest_win_streak($db, $steamid),
        'clan' => player_clan($db, $steamid),
    ];
};

$parsedA = $a !== '' ? $loadPlayer($a) : null;
$parsedB = $b !== '' ? $loadPlayer($b) : null;
$both = $parsedA && $parsedB;

$makeSeries = static function (array $p, string $name, string $color): array {
    $pts = [];
    foreach ($p['elo_series'] as $row) {
        $pts[] = [
            'x' => (int)$row['created'] ?: (int)$row['id'],
            'y' => (float)$row['elo_after'],
            'label' => fmt_date((int)$row['created']) . ' ' . $row['map'],
        ];
    }
    return ['name' => $name, 'color' => $color, 'points' => $pts];
};

page_header('Uporedi igrače', 'compare');
?>
<div class="page-head">
    <div>
        <h1>Uporedi igrače</h1>
        <p>Izaberi dva igrača i uporedi ELO, statistiku iz mečeva, formu i istoriju nastupa.</p>
    </div>
</div>

<form class="card compare-form" method="get" action="compare.php">
    <label>Prvi igrač
        <select name="a" required>
            <option value="">— izaberi igrača —</option>
            <?php foreach ($playersList as $p): ?>
                <option value="<?= h($p['steamid']) ?>" <?= $a === $p['steamid'] ? 'selected' : '' ?>>
                    <?= h($p['name']) ?> (ELO <?= number_format((float)$p['elorank'], 0) ?> · L<?= (int)$p['level'] ?>)
                </option>
            <?php endforeach; ?>
        </select>
    </label>
    <span class="vs-pill">VS</span>
    <label>Drugi igrač
        <select name="b" required>
            <option value="">— izaberi igrača —</option>
            <?php foreach ($playersList as $p): ?>
                <option value="<?= h($p['steamid']) ?>" <?= $b === $p['steamid'] ? 'selected' : '' ?>>
                    <?= h($p['name']) ?> (ELO <?= number_format((float)$p['elorank'], 0) ?> · L<?= (int)$p['level'] ?>)
                </option>
            <?php endforeach; ?>
        </select>
    </label>
    <button type="submit">Uporedi</button>
</form>

<?php if ($a !== '' && $b !== '' && (!$both)): ?>
    <div class="flash flash-error" style="margin-top:16px">Jedan od izabranih igrača nije pronađen u bazi.</div>
<?php endif; ?>

<?php if ($both):
    $ra = $parsedA['rank']; $rb = $parsedB['rank'];
    $aa = $parsedA['agg']; $ab = $parsedB['agg'];
    $eloA = (float)$ra['elorank']; $eloB = (float)$rb['elorank'];
    $row = static function (string $label, string $va, string $vb, ?int $cmp) {
        $aClass = 'vs-val'; $bClass = 'vs-val right';
        if ($cmp !== null && $cmp !== 0) {
            if ($cmp > 0) $aClass .= ' better'; else $bClass .= ' better';
        }
        echo '<div class="vs-row">';
        echo '<div class="' . $aClass . '">' . $va . '</div>';
        echo '<div class="vs-label">' . h($label) . '</div>';
        echo '<div class="' . $bClass . '">' . $vb . '</div>';
        echo '</div>';
    };
    $series = [
        $makeSeries($parsedA, (string)$ra['name'], '#f5a524'),
        $makeSeries($parsedB, (string)$rb['name'], '#5db6ff'),
    ];
    $commonMatches = fetch_all($db,
        "SELECT m.id, m.`map`, m.mode, m.score_t, m.score_ct, m.rounds, m.created,
                pa.team AS team_a, pa.kills AS kills_a, pa.deaths AS deaths_a, pa.won AS won_a, pa.elo_after AS elo_a,
                pb.team AS team_b, pb.kills AS kills_b, pb.deaths AS deaths_b, pb.won AS won_b, pb.elo_after AS elo_b
         FROM csgo_match_players pa
         JOIN csgo_match_players pb ON pb.match_id = pa.match_id AND pb.steamid = ?
         JOIN csgo_matches m ON m.id = pa.match_id
         WHERE pa.steamid = ?
         ORDER BY m.id DESC LIMIT 5",
        'ss', [$b, $a]
    );
?>
<section style="margin-top:22px">
    <div class="compare-heads">
        <div class="live-main" style="padding:18px">
            <div class="compare-card">
                <span class="avatar orange"><?= h(player_initials($ra['name'])) ?></span>
                <div>
                    <div class="player-name-line"><h1 style="font-size:21px;margin:0"><a href="player.php?steamid=<?= urlencode($ra['steamid']) ?>"><?= h($ra['name']) ?></a></h1></div>
                    <div class="player-sub"><span class="badge"><?= h(rank_name((int)$ra['rank'])) ?></span><span>ELO <?= number_format($eloA, 1) ?></span><span>Level <?= (int)$ra['level'] ?></span></div>
                </div>
            </div>
            <div style="margin-top:12px" class="small muted">Forma (poslednjih 10):</div>
            <?= form_pills($parsedA['form']) ?>
        </div>
        <div class="live-main" style="padding:18px">
            <div class="compare-card">
                <span class="avatar blue"><?= h(player_initials($rb['name'])) ?></span>
                <div>
                    <div class="player-name-line"><h1 style="font-size:21px;margin:0"><a href="player.php?steamid=<?= urlencode($rb['steamid']) ?>"><?= h($rb['name']) ?></a></h1></div>
                    <div class="player-sub"><span class="badge"><?= h(rank_name((int)$rb['rank'])) ?></span><span>ELO <?= number_format($eloB, 1) ?></span><span>Level <?= (int)$rb['level'] ?></span></div>
                </div>
            </div>
            <div style="margin-top:12px" class="small muted">Forma (poslednjih 10):</div>
            <?= form_pills($parsedB['form']) ?>
        </div>
    </div>

    <h2>Statistika</h2>
    <div class="card" style="padding:6px 4px">
        <?php
        $row('ELO rejting', number_format($eloA, 1), number_format($eloB, 1), $eloA <=> $eloB);
        $row('Globalni killovi', (string)(int)$ra['kills'], (string)(int)$rb['kills'], (int)$ra['kills'] <=> (int)$rb['kills']);
        $row('Level', (string)(int)$ra['level'], (string)(int)$rb['level'], (int)$ra['level'] <=> (int)$rb['level']);
        $row('Vreme na serveru', h(fmt_duration((int)$ra['time'])), h(fmt_duration((int)$rb['time'])), (int)$ra['time'] <=> (int)$rb['time']);
        $row('Odigranih mečeva', (string)$aa['matches'], (string)$ab['matches'], $aa['matches'] <=> $ab['matches']);
        $row('Pobede / porazi', $aa['wins'] . ' / ' . $aa['losses'], $ab['wins'] . ' / ' . $ab['losses'], $aa['wins'] <=> $ab['wins']);
        $row('Win rate', number_format($aa['win_rate'], 1) . '%', number_format($ab['win_rate'], 1) . '%', $aa['win_rate'] <=> $ab['win_rate']);
        $row('K / D odnos', number_format($aa['kd'], 2), number_format($ab['kd'], 2), $aa['kd'] <=> $ab['kd']);
        $row('ADR', number_format($aa['adr'], 1), number_format($ab['adr'], 1), $aa['adr'] <=> $ab['adr']);
        $row('Headshot %', number_format($aa['hs_pct'], 1) . '%', number_format($ab['hs_pct'], 1) . '%', $aa['hs_pct'] <=> $ab['hs_pct']);
        $row('MVP nagrade', (string)$aa['mvp'], (string)$ab['mvp'], $aa['mvp'] <=> $ab['mvp']);
        $row('Najduži niz pobeda', (string)$parsedA['streak'], (string)$parsedB['streak'], $parsedA['streak'] <=> $parsedB['streak']);
        $row('Novac u banci', number_format($parsedA['money'], 2) . ' €', number_format($parsedB['money'], 2) . ' €', $parsedA['money'] <=> $parsedB['money']);
        ?>
    </div>

    <h2>ELO kroz vreme</h2>
    <div class="card">
        <?= render_line_chart($series, 250, 'Nema dovoljno mečeva za ELO graf.') ?>
    </div>

    <?php if ($commonMatches): ?>
    <h2>Zajednički mečevi</h2>
    <div class="table-wrap">
        <table>
            <thead><tr><th>#</th><th>Datum</th><th>Mapa</th><th class="num">Rezultat</th><th><?= h($ra['name']) ?></th><th><?= h($rb['name']) ?></th><th>Ishod</th></tr></thead>
            <tbody>
            <?php foreach ($commonMatches as $m):
                $aWin = (int)$m['won_a'] === 1; $bWin = (int)$m['won_b'] === 1;
                ?>
                <tr>
                    <td><a href="match.php?id=<?= (int)$m['id'] ?>">#<?= (int)$m['id'] ?></a></td>
                    <td><?= h(fmt_date((int)$m['created'])) ?></td>
                    <td><?= h($m['map']) ?></td>
                    <td class="num"><?= (int)$m['score_t'] ?> : <?= (int)$m['score_ct'] ?></td>
                    <td><?= (int)$m['kills_a'] ?> / <?= (int)$m['deaths_a'] ?> <span class="muted">(<?= h(team_label((int)$m['team_a'])) ?>)</span></td>
                    <td><?= (int)$m['kills_b'] ?> / <?= (int)$m['deaths_b'] ?> <span class="muted">(<?= h(team_label((int)$m['team_b'])) ?>)</span></td>
                    <td>
                        <?php if ($aWin): ?><span class="badge win"><?= h($ra['name']) ?> pobeđuje</span>
                        <?php elseif ($bWin): ?><span class="badge blue"><?= h($rb['name']) ?> pobeđuje</span>
                        <?php else: ?><span class="badge">Nerešeno</span><?php endif; ?>
                    </td>
                </tr>
            <?php endforeach; ?>
            </tbody>
        </table>
    </div>
    <?php endif; ?>
</section>
<?php endif; ?>

<?php if (!$both): ?>
    <div class="empty-state" style="margin-top:18px">
        <h3>Izaberi dva igrača</h3>
        <p>Odaberi oba igrača iz padajuće liste i klikni „Uporedi“ da vidiš uporednu statistiku, ELO graf i zajedničke mečeve.</p>
    </div>
<?php endif; ?>
<?php page_footer(); ?>
