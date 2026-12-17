<?php
declare(strict_types=1);
require __DIR__ . '/lib.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store, max-age=0');

$info = a2s_info();
$out = [
    'ts' => time(),
    'online' => false,
    'name' => '',
    'map' => '',
    'players' => 0,
    'humans' => 0,
    'maxplayers' => 0,
    'bots' => 0,
    'address' => '',
    'player_list' => [],
];

if ($info) {
    $out = array_merge($out, [
        'online' => true,
        'name' => clean_utf8((string)$info['name']),
        'map' => clean_utf8((string)$info['map']),
        'players' => (int)$info['players'],
        'humans' => (int)$info['humans'],
        'maxplayers' => (int)$info['maxplayers'],
        'bots' => (int)$info['bots'],
        'address' => (string)$info['address'],
    ]);
    $out['player_list'] = array_values(array_filter(a2s_players(), static function ($p) {
        return trim((string)($p['name'] ?? '')) !== '';
    }));
}

echo json_encode($out, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
