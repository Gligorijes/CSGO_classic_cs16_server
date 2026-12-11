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