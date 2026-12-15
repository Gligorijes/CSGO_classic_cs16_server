# CS:GO Remake CS 1.6 Server

HLDS/ReHLDS + AMX Mod X 1.10 + CS:GO Mod (O'Zone) — custom izmene i dodaci.

## Stack
- ReHLDS 3.15 (steam_legacy base) + ReGameDLL 5.30 + Metamod-r 1.3
- AMX Mod X 1.10, MySQL (XAMPP) za CS:GO Mod bazu, YaPB 4.4 botovi
- FastDL: Apache (set your URL in server.cfg: `sv_downloadurl`) — obavezno za
  public, jer `models/csgo_v2_skins` ima ~567 MB
- Update: `update_server.bat` je legacy/opasan (SteamCMD `validate` gazi
  ReHLDS/ReGameDLL). Ne pokretati ga na ovom build-u.

## Rezimi igre
Server trenutno ima **2 aktivna rezima** (Retakes je privremeno iskljucen:
`csgo_retakes.amxx` nije ucitan, a `amx_rezim 2` se mapira na Klasiku).
Menja se u igri (admin) i pamti preko restarta (nVault).

| Komanda | Opis |
|---|---|
| `say /meni` | Glavni GUI meni (rezim, profil, oruzje, status servera) |
| `say /rezim` ili `say /modovi` | Meni za promenu rezima |
| `amx_rezim <0\|1\|2>` | Konzola: 0-klasika, 1-DM, 2-Retakes (trenutno -> Klasika) |

### 1) Klasika
Standardni CS 1.6/CS:GO gameplay (bombe/hostage). Privrateno podesavanje iz
`csgo_mod.cfg`: money 800, roundtime 1:55, freezetime, c4timer 35s, nozeva
runda na pocetku mape (`csgo_round_knife`).

### 2) DeathMatch
- Respawn 0.5s posle smrti, spawn dalje od neprijatelja (`info_player_start`)
- Meni za oruzje: `say /dm` (primary + secondary, pamti se po igracu)
- Spawn protect 1.5s, armor + granate (HE/flash/smoke/molotov)
- Cvarovi: `csgo_dm_respawn_time`, `csgo_dm_armor`, `csgo_dm_grenades`,
  `csgo_dm_spawn_protect`

### 3) Retakes — TRENUTNO ISKLJUCENO
- Plugin `csgo_retakes.amxx` je iskljucen u `plugins.ini`; `csgo_mode` svodi
  rezim 2 na Klasiku.
- Kod i cvarovi (`csgo_retakes_*`) su ostali u repo-u za kasnije ukljucivanje.
- Ako mapa nema bombsite (hostage/aim mape), runda igra obicno.

## Ostale dodatke (custom, `scripting/*.sma` -> `plugins/*.amxx`)
- `csgo_roundinfo.amxx` — na kraju runde MVP + licni damage report
  ("kolko si zadao/primio"), prva runda mape moze biti nozeva
  (`csgo_round_knife`)
- `csgo_qol.amxx` — AFK kick (`csgo_afk_limit`, `csgo_afk_warn`) i
  high-ping kicker (`csgo_max_ping`, `csgo_max_ping_warnings`); admini
  sa immunity flagom su izuzeti

## Spektakl moduli (nase faze — sve se kompajlira: `compile_all.bat`)

| Plugin | Komanda | Šta radi |
|---|---|---|
| `csgo_bench.amxx` | `say /bench`, `amx_bench` | Merenje hitrega: tick jitter, tacnost po distanci, 8v8 worst-case autofill |
| `csgo_spray.amxx` | `say /sprayguide`, `say /spray` | Valorant-stil spray: deterministicki recoil po oruzju (13 oruzja), `csgo_spray_trainer` = beskonacna municija + HUD, vizualizacija patterna |
| `csgo_sounds.amxx` | `say /zvukovi` | Hitmarker, headshot ding (odmah na pogodak), kill confirm — postojeci CS zvukovi, bez FastDL |
| `csgo_hud.amxx` | — | CS:GO killfeed (streakovi, HS), damage indikator sa pravcem, T/CT skor, kraj-runde damage report |
| `csgo_crosshair.amxx` | `say /crosshair` | Crosshair switcher: 4 stila, 3 velicine, 8 boja, gap/outline/dot, pamti se (nVault) |
| `csgo_settings.amxx` | `say /postavke`, `say /viewmodel` | Kill flash (ScreenFade), leva/desna ruka, FOV 68/90 |
| `csgo_match.amxx` | — | Warmup faza, match point najava, top-3 ekran na kraju mape |
| `csgo_daily.amxx` | `say /daily` | Dnevni bonus (24h) + streak (7 dana = nedeljni bonus) |
| `csgo_levels.amxx` | `say /level`, `say /xp` | XP/level 1-100: kill/HS/bomb/round/MVP/assist; paran level = case token, neparan = EUR + XP |
| `csgo_cases.amxx` | `say /cases` | Kutije + kljucevi, instant otvaranje, CS:GO odsi po raritetima, 10% StatTrak |
| `csgo_trade.amxx` | `say /trade`, `say /razmena` | P2P trejd skinova + EUR sa obostranom potvrdom |

## StatTrak (promenjeno)
- StatTrak je sada **rara verzija skinova** (10% sansa na drop, `csgo_stattrak_chance`),
  NE na svakom skinu. Broji SAMO ubistva pravih igraca (botovi i TK se ne broje).
- HUD prikazuje ST™ samo kada je equipovani skin ST verzija.

## Skin katalog (2026-12-15)
- `csgo_skins.ini` sadrži **samo zvanične CS:GO / CS2 skinove** (599 skinova,
  provereno protiv Valve `items_game` / ByMykel CSGO-API liste). Uklonjeno je
  607 custom/anime/fake skinova; stari katalog je u git istoriji.
- Uklonjeni su i svi custom modeli iz `csgo_skins.ini` (npr. custom SG552/ELITE/M3/M249
  skinovi); modeli koji su ostali bez reference vise se ne precache-uju.
- Redovi u bazi za uklonjene skinove se ignorišu pri učitavanju (ne prave greške).

## Team noževi (session-only)
- `csgo_team_knives` više ne poziva `csgo_give_skin` — koristi native
  `csgo_apply_default_knife` (core). Nož je samo vizuelni default za sesiju:
  ne upisuje se u `csgo_skins`, ne ulazi u inventar, pa se ne može prodati,
  trejdovati, craftovati ni ponovo farmovati.
- Ako igrač opremi sopstveni (custom) nož, team default ga ne dira.

## Tooling
- `hlds/cstrike/addons/amxmodx/scripting/compile_all.bat` — kompajlira sve `.sma` u
  `plugins/*.amxx` (64/64, 0 warning; zahteva `amxxpc.exe` u `scripting/`;
  verzija mora da odgovara serveru — 1.10.0.5490)
- `tools/send-rcon.ps1` — salje RCON komande lokalnom serveru (challenge handshake)
- `tools/backup-db.ps1` — dump `csgo_mod` baze + kopija `secret.cfg` u `backups/`
  (rotacija: zadnjih 14). Pokreni pre svake veće izmene.
- `hlds/start_public.bat` / `start_local.bat` — čekaju MySQL (port 3306) i Apache
  (port 80) spremne pre starta; HLDS se vrti u watchdog petlji (auto-restart
  posle 5 s ako padne). Za zaustavljanje zatvori prozor.

## Fixovi / unapredjenja trenutnog sistema
- `server.cfg` prepisan (CS:GO stil + sane rate-ovi, logging, FastDL)
- `listip.cfg` i `banned.cfg` kreirani (nisu postojali -> log greska)
- `modules.ini` — explicitno ukljuceni fun/engine/fakemeta/nvault/hamsandwich
- `plugins.ini` — novi plugin block (Custom)
- `custommenuitems.cfg` — stavka "CS:GO Meni (/meni)" za amx_menu
- `csgo_mod.cfg` — `csgo_min_player_filter "3"` (botovi/HLTV ne broje)
- `csgo_accounts` — Steam auto-login je uključen (`csgo_accounts_steam_autologin "1"`);
  autorizovan Steam igrač ne mora da unosi posebnu CS:GO lozinku.

## Poznati problemi / resavanja
- **Baza / Phase 6** — live baza je 13.12.2026. migrirana ALTER-only skriptom
  `scripts/phase6_alter_only.sql` (PK po `steamid`, `money DECIMAL(12,2)`).
  Za novu bazu pusti skriptu pre prvog starta ili koristi `phase6_stabilization.sql`
  kao root. `csgo` DB korisnik namerno nema `DROP`; reset pluginova koristi
  `DELETE FROM`, ne drop tabela.
- **`Duplicate entry ... for key 'PRIMARY'`** — stara šema sa PK
  `(name, steamid)` je uzrok; posle Phase 6 migracije i `csgo_save_type "1"`
  ne bi trebalo da se javlja.
- **MySQL mora da radi pre servera** — `start_public.bat` / `start_local.bat`
  sada čekaju port 3306 (do 30 s) pre starta HLDS-a; ako se server startuje
  ručno (`hlds.exe`), prvo startovati MySQL (XAMPP panel) inače CS:GO Mod radi
  bez baze (skini/rangovi se ne čuvaju).
- **FastDL za javni server** — `sv_downloadurl` u `server.cfg` je LAN adresa
  (`http://192.168.0.15/fastdl/`). Za javni server upiši javni URL u
  `secret.cfg` (exec-uje se posle `server.cfg`, pa pregažuje vrednost).
- **Onemogućene mape** — `csgo_cobblestone` je sklonjena iz `maps/` (precache
  preko 512 modela ruši HLDS; engine limit se ne može podići); vidi
  `backups/disabled-maps/` i `configs/maps.ini`.
- **Velike CS:GO mape (heap)** — `csgo_dust2_new`, `csgo_dust20`, `csgo_dust3`
  su padale sa `Cache_TryAlloc ... greater then free hunk`; rešeno sa
  `-heapsize 131072` u `start_public.bat` / `start_local.bat` (provereno
  15.12.2026: sve tri mape se učitavaju).
- **`set_skin` sa `NONE`** — popravljeno 15.12.2026: ranije je `ArrayGetArray(skins, -1)`
  pucao (`Invalid index -1`, runtime error 10) pri skidanju skina / uklanjanju
  poslednje kopije / trade-u / učitavanju nepoznatog ACTIVE skina.
- **Tick spike ~95 ms** — i dalje prisutan u `bench.log` (~45 s period, i na
  praznom serveru); nije uzrok plugin kod. Treba dedikovana mašina ili dalja
  izolacija OS/Steam sloja.
- **Clan bank nije transakcion** — klanski bankarski tokovi su i dalje
  memory-authoritative sa full-row upisom (nema `csgo_clan_bank_commit`);
  sledeći korak ako zatreba. Trade je atomski (Phase 6).
- **CRC mismatch warninge** za engine/server — normalno kada se koriste
  ReHLDS/ReGameDLL, ne uticu na igru.

## Debugging
- `scripting/` ima `.sma` izvore; kompajliranje:
  ```
  cd hlds\cstrike\addons\amxmodx\scripting
  .\amxxpc.exe csgo_naziv.sma -o..\plugins\csgo_naziv.amxx
  ```
- Logovi: `hlds\logs\` (qconsole arhive), `addons\amxmodx\logs\`.
  `-condebug` je uklonjen iz start skripti; `tools/rotate-logs.ps1` arhivira
  velike logove pre starta.