<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

$db = db();
$steamid = trim((string)($_GET['steamid'] ?? ''));
if ($steamid === '') {
    page_error('Igrač nije izabran', 'Nedostaje parametar steamid.', 'players');
}

$rank = fetch_one($db,
    "SELECT r.*, COALESCE(l.level, 1) AS level, COALESCE(l.xp, 0) AS xp
     FROM csgo_ranks r
     LEFT JOIN csgo_levels l ON l.steamid = r.steamid
     WHERE r.steamid = ? LIMIT 1",
    's', [$steamid]
);
if (!$rank) {
    page_error('Igrač nije nađen', 'Nema podataka za SteamID ' . $steamid . '.', 'players');
}

$moneyRow = fetch_one($db, "SELECT money FROM csgo_data WHERE steamid = ? LIMIT 1", 's', [$steamid]);
$scrapRow = fetch_one($db, "SELECT scraps FROM csgo_scraps WHERE steamid = ? LIMIT 1", 's', [$steamid]);
$agg = player_agg($db, $steamid);
$form = player_recent_form($db, $steamid, 10);
$eloSeriesRaw = player_elo_series($db, $steamid, 30);
$clan = player_clan($db, $steamid);
$streak = player_longest_win_streak($db, $steamid);
$history = player_history($db, $steamid, 15, 0);
$skins = fetch_all($db,
    "SELECT weapon, skin, `count` FROM csgo_skins
     WHERE steamid = ? AND weapon NOT LIKE '% ACTIVE'
     ORDER BY weapon, skin LIMIT 200",
    's', [$steamid]
);
$punishments = fetch_all($db,
    "SELECT admin_name, action, reason, minutes, created
     FROM csgo_punishments WHERE target_steamid = ?
     ORDER BY id DESC LIMIT 10",
    's', [$steamid]
);

$elo = (float)$rank['elorank'];
$globalRankRow = fetch_one($db, "SELECT COUNT(*) + 1 AS pos FROM csgo_ranks WHERE elorank > ?", 'd', [$elo]);
$globalRank = (int)($globalRankRow['pos'] ?? 0);
$totalRanked = (int)(db_scalar($db, "SELECT COUNT(*) FROM csgo_ranks") ?? 0);

$level = max(1, (int)$rank['level']);
$xp = max(0, (int)$rank['xp']);
if ($level >= 100) {
    $levelCurXp = 1; $levelNeedXp = 1; $levelPct = 100; $xpLeft = 0;
} else {
    $curTotal = level_xp_total($level);
    $nextTotal = level_xp_total($level + 1);
    $levelCurXp = max(0, $xp - $curTotal);
    $levelNeedXp = max(1, $nextTotal - $curTotal);
    $levelPct = min(100, max(0, ($levelCurXp * 100.0) / $levelNeedXp));
    $xpLeft = max(0, $nextTotal - $xp);
}

$series = [[
    'name' => 'ELO',
    'color' => '#f5a524',
    'points' => array_map(static function ($row) {
        return [
            'x' => (int)$row['created'] ?: (int)$row['id'],
            'y' => (float)$row['elo_after'],
            'label' => fmt_date((int)$row['created']) . ' ' . $row['map'] . ' (' . ((int)$row['won'] === 1 ? 'W' : 'L') . ')',
        ];
    }, $eloSeriesRaw),
]];

page_header((string)$rank['name'], 'players');
?>
<section class="card" style="margin-bottom:18px">
    <div class="player-hero">
        <span class="avatar orange"><?= h(player_initials((string)$rank['name'])) ?></span>
        <div style="flex:1;min-width:220px">
            <div class="player-name-line">
                <h1><?= h($rank['name']) ?></h1>
                <span class="badge"><?= h(rank_name((int)$rank['rank'])) ?></span>
                <span class="badge blue">Level <?= $level ?></span>
                <?php if ($clan): ?>
                    <a class="badge purple" href="clan.php?id=<?= (int)$clan['id'] ?>">🛡 <?= h($clan['name']) ?> · <?= h(role_name((int)$clan['flag'])) ?></a>
                <?php endif; ?>
            </div>
            <div class="player-sub">
                <span class="mono-cell"><?= h($rank['steamid']) ?></span>
                <span>·</span>
                <span>Poslednja poseta: <?= h(fmt_time((int)$rank['lastvisit'])) ?></span>
                <span>·</span>
                <span>Na serveru od: <?= h(fmt_date((int)$rank['firstvisit'])) ?></span>
            </div>
        </div>
        <div class="row">
            <a class="btn btn-ghost btn-sm" href="compare.php?a=<?= urlencode($steamid) ?>">⚔ Uporedi</a>
            <a class="btn btn-ghost btn-sm" href="players.php">Svi igrači</a>
        </div>
    </div>
</section>

<div class="grid">
    <div class="card stat-card accent">
        <div class="label">ELO rejting</div>
        <div class="value"><?= number_format($elo, 1) ?></div>
        <div class="sub"><?= h(rank_name((int)$rank['rank'])) ?> · #<?= $globalRank ?> od <?= $totalRanked ?> igrača</div>
    </div>
    <div class="card stat-card blue">
        <div class="label">Level / XP</div>
        <div class="value"><?= $level ?> <span class="muted" style="font-size:13px;font-weight:600">/ 100</span></div>
        <div class="progress blue"><span style="width: <?= number_format($levelPct, 1) ?>%"></span></div>
        <div class="sub"><?= $level >= 100 ? 'Maksimalan nivo' : number_format($levelCurXp) . ' / ' . number_format($levelNeedXp) . ' XP · još ' . number_format($xpLeft) . ' do nivoa ' . ($level + 1) ?></div>
    </div>
    <div class="card stat-card green">
        <div class="label">Stanje (EUR)</div>
        <div class="value"><?= number_format((float)($moneyRow['money'] ?? 0), 2) ?> €</div>
        <div class="sub">Scrap: <?= (int)($scrapRow['scraps'] ?? 0) ?> · CS:GO ekonomija</div>
    </div>
    <div class="card stat-card">
        <div class="label">Ukupno killova / vreme</div>
        <div class="value"><?= (int)$rank['kills'] ?> <span class="muted" style="font-size:13px;font-weight:600">killova</span></div>
        <div class="sub">Vreme na serveru: <?= h(fmt_duration((int)$rank['time'])) ?></div>
    </div>
</div>

<h2>Match statistika <span class="badge">samo računati mečevi</span></h2>
<div class="grid">
    <div class="card stat-card">
        <div class="label">Mečevi</div>
        <div class="value"><?= $agg['matches'] ?></div>
        <div class="sub"><?= $agg['wins'] ?> pobeda · <?= $agg['losses'] ?> poraza · <?= number_format($agg['win_rate'], 1) ?>% win rate</div>
    </div>
    <div class="card stat-card">
        <div class="label">K / D</div>
        <div class="value"><?= $agg['kills'] ?> / <?= $agg['deaths'] ?></div>
        <div class="sub">K/D <?= number_format($agg['kd'], 2) ?></div>
    </div>
    <div class="card stat-card">
        <div class="label">ADR</div>
        <div class="value"><?= number_format($agg['adr'], 1) ?></div>
        <div class="sub"><?= $agg['rounds'] ?> odigranih rundi</div>
    </div>
    <div class="card stat-card">
        <div class="label">Headshot %</div>
        <div class="value"><?= number_format($agg['hs_pct'], 1) ?>%</div>
        <div class="sub"><?= $agg['hs'] ?> HS killova</div>
    </div>
    <div class="card stat-card">
        <div class="label">MVP</div>
        <div class="value"><?= $agg['mvp'] ?></div>
        <div class="sub">najduži niz pobeda: <?= $streak ?></div>
    </div>
</div>

<h2>ELO kroz vreme i forma</h2>
<div class="grid-2">
    <div class="card">
        <h3>ELO rejting po mečevima</h3>
        <?= render_line_chart($series, 240, 'Još nema dovoljno odigranih mečeva za ELO graf.') ?>
    </div>
    <div class="stack">
        <div class="card">
            <h3>Forma <span class="muted small">(poslednjih 10 mečeva)</span></h3>
            <?= form_pills($form) ?>
            <div class="small muted" style="margin-top:10px">Zeleno = pobeda (W), crveno = poraz (L). Pređi mišem preko oznake za detalje meča.</div>
        </div>
        <div class="card">
            <h3>Klan</h3>
            <?php if ($clan): ?>
                <p style="margin-top:0"><a href="clan.php?id=<?= (int)$clan['id'] ?>"><strong><?= h($clan['name']) ?></strong></a> · <?= h(role_name((int)$clan['flag'])) ?></p>
                <div class="row small muted">
                    <span>Nivo klana: <strong><?= (int)$clan['level'] ?></strong></span>
                    <span>Banka: <strong><?= number_format((float)$clan['money'], 2) ?> €</strong></span>
                    <span>Članovi: <strong><?= (int)$clan['member_count'] ?></strong></span>
                </div>
                <div class="small muted" style="margin-top:8px">Uplate: <?= number_format((float)$clan['deposit'], 2) ?> € · Isplate: <?= number_format((float)$clan['withdraw'], 2) ?> €</div>
            <?php else: ?>
                <p class="muted" style="margin:0">Igrač trenutno nije član nijednog klana. U igri ukucaj <code>/clan</code> za klan meni.</p>
            <?php endif; ?>
        </div>
    </div>
</div>

<h2>Poslednji mečevi</h2>
<?php if (!$history): ?>
    <div class="empty-state"><p>Nema zabeleženih mečeva za ovog igrača.</p></div>
<?php else: ?>
<div class="table-wrap">
    <table>
        <thead>
        <tr>
            <th>#</th><th>Datum</th><th>Mapa</th><th>Režim</th><th class="num">Rezultat</th><th>Tim</th>
            <th class="num">K / D</th><th class="num">ADR</th><th class="num">HS %</th><th>Ishod</th><th class="num">ELO</th>
        </tr>
        </thead>
        <tbody>
        <?php foreach ($history as $m):
            $pr = max(1, (int)$m['prows']);
            $mAdr = ((int)$m['damage']) / $pr;
            $mHs = ((int)$m['kills']) > 0 ? ((int)$m['hs'] * 100 / (int)$m['kills']) : 0;
            $delta = (float)$m['elo_after'] - (float)$m['elo_before'];
            ?>
            <tr>
                <td><a href="match.php?id=<?= (int)$m['id'] ?>">#<?= (int)$m['id'] ?></a></td>
                <td><?= h(fmt_time((int)$m['created'])) ?></td>
                <td><?= h($m['map']) ?></td>
                <td><span class="badge mode-<?= h(mode_class((int)$m['mode'])) ?>"><?= h(mode_name((int)$m['mode'])) ?></span></td>
                <td class="num"><?= (int)$m['score_t'] ?> : <?= (int)$m['score_ct'] ?></td>
                <td><span class="<?= h(team_class((int)$m['team'])) ?>"><?= h(team_label((int)$m['team'])) ?></span></td>
                <td class="num"><?= (int)$m['kills'] ?> / <?= (int)$m['deaths'] ?></td>
                <td class="num"><?= number_format($mAdr, 1) ?></td>
                <td class="num"><?= (int)$mHs ?>%</td>
                <td>
                    <?= ((int)$m['won'] === 1) ? '<span class="badge win">WIN</span>' : '<span class="badge loss">LOSS</span>' ?>
                    <?= ((int)$m['mvp'] === 1) ? '<span class="badge mvp">MVP</span>' : '' ?>
                </td>
                <td class="num <?= $delta >= 0 ? 'pos' : 'neg' ?>"><?= ($delta >= 0 ? '+' : '') . number_format($delta, 1) ?></td>
            </tr>
        <?php endforeach; ?>
        </tbody>
    </table>
</div>
<?php endif; ?>

<details class="card" style="margin-top:20px">
    <summary><span>Inventar skinova <span class="badge"><?= count($skins) ?></span></span></summary>
    <div class="details-body">
        <?php if (!$skins): ?>
            <p class="muted">Nema skinova u inventaru.</p>
        <?php else: ?>
        <div class="table-wrap">
            <table>
                <thead><tr><th>Oružje</th><th>Skin</th><th class="num">Kopije</th></tr></thead>
                <tbody>
                <?php foreach ($skins as $s): ?>
                    <tr><td><?= h($s['weapon']) ?></td><td><?= h($s['skin']) ?></td><td class="num"><?= (int)$s['count'] ?></td></tr>
                <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <?php endif; ?>
    </div>
</details>

<?php if ($punishments): ?>
<details class="card" style="margin-top:14px">
    <summary><span>Istorija kazni <span class="badge"><?= count($punishments) ?></span></span></summary>
    <div class="details-body">
        <div class="table-wrap">
            <table>
                <thead><tr><th>Datum</th><th>Akcija</th><th>Admin</th><th>Razlog</th><th class="num">Minuta</th></tr></thead>
                <tbody>
                <?php foreach ($punishments as $p): ?>
                    <tr>
                        <td><?= h(fmt_time((int)$p['created'])) ?></td>
                        <td><span class="badge"><?= h($p['action']) ?></span></td>
                        <td><?= h($p['admin_name']) ?></td>
                        <td><?= h($p['reason']) ?></td>
                        <td class="num"><?= (int)$p['minutes'] ?></td>
                    </tr>
                <?php endforeach; ?>
                </tbody>
            </table>
        </div>
    </div>
</details>
<?php endif; ?>

<?php page_footer(); ?>
