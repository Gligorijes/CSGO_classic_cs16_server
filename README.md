# CS:GO Remake CS 1.6 Server

HLDS/ReHLDS + AMX Mod X 1.10 + CS:GO Mod (O'Zone) — custom izmene i dodaci.

## Stack
- ReHLDS 3.15 (steam_legacy base) + ReGameDLL 5.30 + Metamod-r 1.3
- AMX Mod X 1.10, MySQL (XAMPP) za CS:GO Mod bazu, YaPB 4.4 botovi
- FastDL: Apache na `http://89.216.172.186:8080/cstrike/`
- Update: `update_server.bat` (validate + steam_legacy)

## Rezimi igre (novo)
Server ima 3 rezima. Menja se u igri (admin) i pamti preko restarta (nVault).

| Komanda | Opis |
|---|---|
| `say /meni` | Glavni GUI meni (rezim, profil, oruzje, status servera) |
| `say /rezim` ili `say /modovi` | Meni za promenu rezima |
| `amx_rezim <0\|1\|2>` | Konzola: 0-klasika, 1-DM, 2-Retakes |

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

### 3) Retakes
- Svaki round randam bombsite, teleport oko site-a, svima full armor,
  C4 slucajnom T, CT dobija defusa
- Cvarovi: `csgo_retakes_radius`, `csgo_retakes_armor`,
  `csgo_retakes_defuser`, `csgo_retakes_money`, `csgo_retakes_start_hp`
- Ako mapa nema bombsite (hostage/aim mape), runda igra obicno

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
| `csgo_sounds.amxx` | `say /zvukovi` | Hitmarker, headshot ding (odmah na pogodak), kill confirm — postojeci CS zvuиci, bez FastDL |
| `csgo_hud.amxx` | — | CS:GO killfeed (streakovi, HS), damage indikator sa pravcem, T/CT skor, kraj-runde damage report |
| `csgo_crosshair.amxx` | `say /crosshair` | Crosshair switcher: velicina (32/64) + 8 boja, pamti se (nVault) |
| `csgo_settings.amxx` | `say /postavke`, `say /viewmodel` | Kill flash (ScreenFade), leva/desna ruka, FOV 68/90 |
| `csgo_match.amxx` | — | Warmup faza, match point najava, top-3 ekran na kraju mape |
| `csgo_daily.amxx` | `say /daily` | Dnevni bonus (24h) + streak (7 dana = nedeljni bonus) |
| `csgo_levels.amxx` | `say /level`, `say /xp` | XP/level 1-100: kill/HS/bomb/round/MVP/assist; paran level = case token, neparan = EUR + XP |
| `csgo_cases.amxx` | `say /cases` | Kutije + kljucevi, instant otvaranje, CS:GO odsi po raritetima, 10% StatTrak |
| `csgo_trade.amxx` | `say /trade` | P2P trejd skinova + EUR sa obostranom potvrdom i atomicnom proverom |

## StatTrak (promenjeno)
- StatTrak je sada **rara verzija skinova** (10% sansa na drop, `csgo_stattrak_chance`),
  NE na svakom skinu. Broji SAMO ubistva pravih igraca (botovi i TK se ne broje).
- HUD prikazuje ST™ tylko kada je equipovani skin ST verzija.

## Tooling
- `compile_all.bat` — kompajlira sve `.sma` u `plugins/*.amxx` (zahteva `amxxpc.exe`
  u `scripting/`; verzija mora da odgovara serveru — 1.10.0.5490)
- `tools/send-rcon.ps1` — salje RCON komande lokalnom serveru (challenge handshake)

## Fixovi / unapredjenja trenutnog sistema
- `server.cfg` prepisan (CS:GO stil + sane rate-ovi, logging, FastDL)
- `listip.cfg` i `banned.cfg` kreirani (nisu postojali -> log greska)
- `modules.ini` — explicitno ukljuceni fun/engine/fakemeta/nvault/hamsandwich
- `plugins.ini` — novi plugin block (Custom)
- `custommenuitems.cfg` — stavka "CS:GO Meni (/meni)" za amx_menu
- `csgo_mod.cfg` — `csgo_min_player_filter "3"` (botovi/HLTV ne broje)

## Poznati problemi / resavanja
- **`Duplicate entry ... for key 'PRIMARY'`** (CS:GO Ranks/Core) — javlja se ako
  u MySQL ostaje "visak" redova (npr. nakon promene `csgo_save_type`). Proveriti
  u `csgo_mod` bazi da igrac ima jedan red po `STEAM_ID/nick` kljucu i obrisati
  duplikate; nakon toga radi normalno.
- **MySQL mora da radi pre servera** — `start_public.bat` startuje XAMPP; ako se
  server startuje rucno (`hlds.exe`), prvo startovati MySQL (XAMPP panel) inace
  CS:GO Mod radi bez baze (skini/rangovi se ne cuvaju).
- **CRC mismatch warninge** za engine/server — normalno kada se koriste
  ReHLDS/ReGameDLL, ne uticu na igru.

## Debugging
- `scripting/` ima `.sma` izvore; kompajliranje:
  ```
  cd hlds\cstrike\addons\amxmodx\scripting
  .\amxxpc.exe csgo_naziv.sma -o..\plugins\csgo_naziv.amxx
  ```
- Logovi: `hlds\qconsole.log`, `addons\amxmodx\logs\`