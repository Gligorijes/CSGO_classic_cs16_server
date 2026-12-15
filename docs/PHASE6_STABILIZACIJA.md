# Faza 6 — Stabilizacija, bezbednost i integritet podataka

Datum: 2026-12-13
Status: implementirano, kompajlirano (62/62, 0 warning), migracija primenjena
na live uz backup. Live je 2026-12-13. migriran ALTER-only varijantom
(`scripts/phase6_alter_only.sql`) jer `csgo` DB korisnik nema `DROP`.

Ovaj dokument opisuje šta je urađeno, kako je verifikovano i kako se vraća
(rollback) ako zatreba.

---

## 1. Sigurnost naloga (csgo_accounts)

- Lozinke se više **ne upisuju** u `setinfo` / `config.cfg` (plaintext je uklonjen
  iz koda). Igrač je mora uneti pri svakoj konekciji.
- Novi format: `sha256$<iterations>$<salt>$<hex>` (salted, iterirani SHA-256,
  `PASSWORD_ITERATIONS = 1200`, salt iz `random_num`, bez `get_random_bytes`).
- Legacy redovi (MD5 ili plaintext) se prihvataju **samo jednom** i automatski
  migriraju na novi format pri prvom uspešnom loginu.
- Steam auto-login je sada **uključen** (`csgo_accounts_steam_autologin "1"`):
  autorizovan Steam korisnik se vezuje za svoj SteamID bez dodatne CS:GO lozinke.
  Za servere gde se traži posebna lozinka, postavi cvar na `0`.
- Kolona `csgo_accounts.pass` proširena na `VARCHAR(192)` (idempotentnim
  `ALTER ... MODIFY` pri startu i u migraciji).

## 2. Integritet podataka (šema)

Migracija: `scripts/phase6_stabilization.sql` (nema `USE`, bezbedna za copy).
Rollback: `scripts/phase6_rollback.sql`.

Primenjeno:
- `csgo_skins` i `csgo_stattrak_skins`: novi PK `(steamid, weapon, skin)`;
  duplikati (rename igrača) se **sabiraju** (`SUM(count)`), ništa se ne gubi.
  Stare tabele ostaju kao `*_old_phase6` (snapshot za rollback).
- `csgo_data.money`: `FLOAT` → `DECIMAL(12,2)` (egzaktan novac).
- PK normalizacija na `steamid` (ili `steamid, clan` za prijave):
  `csgo_data`, `csgo_accounts`, `csgo_daily`, `csgo_hud`, `csgo_levels`,
  `csgo_ranks`, `csgo_scraps`, `csgo_clans_members`, `csgo_clans_applications`,
  `csgo_stattrak`.
- Nove tabele: `csgo_case_inventory` (cases + backticked `keys`),
  `csgo_trade_ledger` (UNIQUE `trade_key` = idempotencija trejda).

Preduslov: `csgo_save_type "1"` (SteamID). U `csgo_mod.cfg` je već `1`.

## 3. Atomski trade

- Nova core native funkcija `csgo_trade_commit` (signature u `include/csgomod.inc`).
- Ceo trade (ledger, novac, skinovi) ide u **jednu MySQL transakciju** na
  shared sync konekciji: `START TRANSACTION` → `INSERT ledger` (UNIQUE key) →
  `SELECT ... FOR UPDATE` na novcu i skinovima → UPDATE/DELETE/INSERT →
  `COMMIT`. Na svaku grešku `ROLLBACK`, memorija se **ne dira**.
- Memorija se menja tek posle `COMMIT` (bez dodatnih DB upisa), pa nema
  "pola trade-a".
- Podrška za više kopija istog skina (`multipleSkins`): brojanje se poštuje
  i na strani baze (`count ± N`) i u memoriji.
- `csgo_trade.apply_trade` i `csgo_transfer.transfer_handle` koriste isti native.

## 4. Session/identity guardovi

Za svaki slot se vodi `playerSession[id]` (inkrement na konekciji), a async
SQL callbackovi odbacuju rezultat ako je slot u međuvremenu preuzeo drugi igrač:
`core`, `accounts`, `cases`, `trade`, `craft`, `daily`, `levels`, `ranks`,
`stattrak`, `clans`.

## 5. SQL init — retry umesto tihog pada

`cd_sql_init` (u `include/csgo_data.inc`) sada vraća `false` na grešku i
oslobađa handle. Pluginovi koji ga koriste (daily/levels/craft) proveravaju
rezultat, postavljaju `sqlConnected = false` i ponavljaju kroz
`set_task(2.0, "sql_init")`. `csgo_core` ima ograničen broj retry-ja i takođe
izvršava StatTrak `CREATE` i koristi `ADD COLUMN IF NOT EXISTS`.

## 6. Ostale popravke

- `csgo_cases`: backtick oko rezervisane reči `keys`; `has_skin()` čita struct;
  `csgo_give_skin` se poštuje; refund kutije+ključa ako dodela skina padne;
  escape imena za SQL (`playerSafeName`).
- `csgo_craft`: ispravan parsing headera (`KNIFE - 500.0`), `needed[]` bounds
  (`MAX_SKIN_MAP`), rollback ulaza ako trade-up output padne.
- `csgo_db`: ping/reconnect mrtve konekcije.
- `csgo_core`: `core_sql_exec` oslobađa handle u svim granama; clear-database
  petlja ispravljena na `DATA_LOADED`; money native-i zahtevaju `DATA_LOADED`.

## 7. `.inl` modularizacija

Jedan `.sma` → jedan `.amxx` (nema novih pluginova), kod razdvojen u
`scripting/modules/<plugin>/*.inl` sa istim redosledom include-a:

- `ranks`: state, time_utils, rating, persistence, hud, statistics
- `trade`: skin_map, session, builder, offer, execution
- `accounts`: crypto, auth, persistence
- `cases`: init, menus, persistence
- `craft`: config, persistence, scrap, tradeup
- `clans`: init, main_menu, manage, applications, wars, info, persistence, logic
- `core`: connect, skins_menu, exchange, market, admin, gameplay, persistence,
  natives, helpers, skin_ops, trade, helpers2

Redosled u `plugins.ini`, native/forward potpisi, komande i cvarovi su nepromenjeni.

## 8. Verifikacija

- Kompilacija: **62/62 `.sma` OK, 0 error, 0 warning** (`amxxpc.exe`).
- Staging (`csgo_mod_staging`): primenjena migracija → smoke test (ledger
  idempotencija, `SELECT ... FOR UPDATE`, upsert skinova, `keys`, refund) →
  rollback → ponovna migracija. Svi rezultati očekivani.
- Test brojanja kopija: 3 kopije − 2 = 1 kod davaoca, +2 kod primaoca;
  novac 100 → 90 i 5 → 15; dupli `trade_key` pada (idempotencija).
- Live (`csgo_mod`): dump pre migracije, migracija primenjena (exit 0),
  šema proverena (PK-ovi, `money` decimal, `pass` 192, nove tabele).

## 9. Deploy / rollback

Deploy (binarni):
1. Backup `plugins/` (uradio: `%TEMP%\csgo-plugins-backup-<timestamp>`).
2. Kopiraj `.amxx` iz build izlaza u `addons/amxmodx/plugins/`
   (db, core, transfer, trade, accounts, cases, craft, daily, levels, ranks,
   stattrak, clans).
3. Restart servera (HLDS trenutno nije pokrenut).

Rollback:
1. Vrati stare `.amxx` iz backup foldera.
2. `mysql csgo_mod < scripts/phase6_rollback.sql` (vraća stare PK-ove i
   `csgo_skins` snapshot; **ne** skuplja `pass` jer bi to odseklo hash).
3. Restart.

## 10. Poznati rizici / sledeći korak

- HLDS runtime test (load + login/skin/trade regresija) nije izvršen u ovoj
  sesiji; server nije bio pokrenut. Pre puštanja u rad uraditi jedan
  kontrolisani start i proveriti `logs/` (`csgo-error.log`, `csgo-trade.log`).
- Klanski bankarski tokovi ostaju memory-authoritative sa full-row upisom
  (jedna sync konekcija = FIFO); nisu prebačeni u transakcije jer bi to
  zahtevalo novi native. Ako zatreba, sledeći korak je `csgo_clan_bank_commit`.
- Backup putanje: dump `%TEMP%\csgo_mod-live-pre-phase6-*.sql`, izvorni
  snapshot `%TEMP%\csgo-pre-stabilization-*`, kolone `%TEMP%\csgo-columns.tsv`.

---

## 11. Dopuna 2026-12-15 — runtime verifikacija i fixevi

- Build: **64/64 `.sma` OK, 0 error, 0 warning** (`scripting/compile_all.bat`).
- HLDS runtime test (15.12.): boot na `de_dust2`, **58/58 pluginova running**,
  deljeni DB sloj radi; skin katalog očišćen na **599 zvaničnih CS:GO/CS2 skinova**
  (ranije 1206; 607 custom skinova uklonjeno).
- `set_skin(id, weapon, ..., NONE)` fix (`modules/core/skin_ops.inl`): runtime
  error 10 `Invalid index -1 (count: 1206)` se više ne javlja (meni default,
  uklanjanje poslednje kopije, trade, nepoznat ACTIVE red iz baze).
- Team knives: novi native `csgo_apply_default_knife` (session-only, bez DB-a i
  inventara); stari `csgo_give_skin` faucet je uklonjen. Bug-granted
  `M9 Bayonet | Doppler Sapphire` red je obrisan iz `csgo_skins`.
- Map sweep (sve `csgo_*` mape):
  - `csgo_cobblestone` i dalje ruši HLDS (`precache over 512 limit`) → mapa
    onemogućena (sklonjena u `backups/disabled-maps/`, izbačena iz `maps.ini`).
  - `csgo_dust2_new`, `csgo_dust20`, `csgo_dust3` padale sa
    `Cache_TryAlloc ... greater then free hunk` → rešeno sa `-heapsize 131072`
    u `start_public.bat` / `start_local.bat` (provereno: sve tri se učitavaju).
  - Ostale `csgo_*` mape: OK (ukupno 18/22 testirano iz prvog prolaza + 3 fixovane).
- DB cleanup: obrisano 19 stale redova u `csgo_skins` i 2 u `csgo_stattrak_skins`
  (uklonjeni custom skinovi) + 1 bug-granted team knife red.
- `tools/backup-db.ps1`: dump baze + kopija `secret.cfg` (rotacija 14);
  napravljen dump `backups/db/csgo_mod-20261215-084524.sql`.
- Start skripte: čekaju MySQL (3306) / Apache (80), HLDS watchdog auto-restart
  posle 5 s (testirano kill-om HLDS-a); `send-rcon.ps1` ASCII-only (radi u
  Windows PowerShell 5.1).
- Nije testirano sa pravim ljudskim klijentom (nema klijenta u okruženju):
  equip/unequip iz menija, trade, team knives in-game, cases otvaranje.
