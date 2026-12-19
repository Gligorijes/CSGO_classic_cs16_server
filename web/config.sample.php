<?php
// Kopiraj u config.php i popuni vrednosti (config.php se ne commituje).
// Lozinke za admin panel se cuvaju kao password_hash() (bcrypt), nikad plain tekst.
return [
    'db_host' => '127.0.0.1',
    'db_name' => 'csgo_mod',
    'db_user' => 'csgo_web',
    'db_pass' => 'CHANGE_ME',
    'server_host' => '127.0.0.1',
    'server_port' => 27015,
    'server_public_ip' => '192.168.0.21',
    'site_title' => 'CS:GO Remake 1.6',

    // RCON lozinka (ista kao rcon_password u hlds/cstrike/secret.cfg).
    // Koristi se samo na serveru (admin.php) za slanje kazni iz web panela.
    'rcon_password' => 'CHANGE_ME',

    // Admin nalozi za web panel: korisnicko ime => password_hash('lozinka', PASSWORD_DEFAULT)
    // Primer za dodavanje novog admina preko PHP CLI:
    //   php -r "echo password_hash('MojaLozinka', PASSWORD_DEFAULT), PHP_EOL;"
    'admin_users' => [
        // 'admin' => '$2y$10$...',
    ],

    // Folderi sa logovima za pregled u admin panelu (labela => putanja).
    'log_dirs' => [
        'AMXX' => 'C:/cs16_server/hlds/cstrike/addons/amxmodx/logs',
        'Server' => 'C:/cs16_server/hlds/cstrike/logs',
    ],
];
