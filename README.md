# CS:GO Remake CS 1.6 Server

ReHLDS 3.15 + ReGameDLL 5.30 + Metamod-r 1.3 + AMX Mod X 1.10.0.5490 + YaPB 4.4 botovi + MySQL (XAMPP) + FastDL (Apache).  
Glavni folder: `C:\cs16_server` · Server: `192.168.0.22:27015` · Web panel: `http://192.168.0.22/csgo/`

## Stack i build
- **ReHLDS 3.15 / ReGameDLL 5.30** (`hlds/hlds.exe`, start preko `hlds/start_public.bat` ili `start_local.bat`)
- **AMX Mod X 1.10.0.5490** — kompajler i include-i usklađeni na istu verziju (`scripting/amxxpc.exe`, `amxxpc32.dll`, `include/`); sve pluginove kompajlira `compile_all.bat` (77/77, 0 warninga)
- **Custom pluginovi** (71 pluginova running) u `addons/amxmodx/configs/plugins.ini`; izvori su `scripting/csgo_*.sma` (+ `modules/` include fajlovi za core/ranks/clans/accounts/cases/craft/trade)
- **MySQL** baza `csgo_mod` (XAMPP). Plugin koristi dedicated `csgo` user (u gitignored `hlds/cstrike/secret.cfg`), web panel SELECT-only `csgo_web` user (gitignored `web/config.php` / `C:\xampp\htdocs\csgo\config.php`)
- **FastDL**: `sv_downloadurl "http://192.168.0.22/cstrike/"`, `C:\xampp\htdocs\cstrike` se sync-uje iz `hlds\cstrike` kroz `tools/deploy-local.ps1`
- **Botovi**: YaPB 4.4; `mp_maxplayers 16`, public default **8 botova = 4v4** (`yb_quota 8`, `yb_quota_mode normal`) da klijent ne gubi FPS kada si sam; botovi se slobodno kreću i igraju (`yb_freeze_bots 0`); tokom aktivnog Mix 5v5 meča quota se privremeno prebacuje na `fill 10`, a posle mix-a se vraća na 8 botova. `yb_autovacate 1` čuva slotove za ljude.

## Rezimi igre
Menja se u igri: **M → Igraj i režim → Promeni režim igre** (admin), ili `amx_rezim <0|1|2>`; pamti se u nVault (`csgo_mode.vault`).

| Režim | Opis |
|---|---|
| `0` Klasika | Standardni CS 1.6/CS:GO gameplay, warmup (`/ready`), noževa runda, ekonomija, halftime, overtime, RTV |
| `1` DeathMatch | Respawn 0.5s, spawn dalje od neprijatelja, `/dm` loadout (primarno + pistolj), armor/granate, spawn protection |
| `2` Retakes v3 | Auto-plant C4 na random bombsite, CT retake / T defend, dinamičan balans timova, odvojen CT/T loadout |

### Retakes v3 loadout
- `/retake` otvara meni: **CT primarno**, **T primarno**, **CT pistolj**, **T pistolj** (posebno se pamti po igraču u nVault-u, stari format se automatski migrira)
- Opcije: Random / M4A1 / AK-47 / AWP / Scout / Famas / Galil / MP5 Navy; pistolji: Random / USP / Glock-18 / Deagle / Five-SeveN / Dual Elites / P228
- Brzi unos bez menija: `say /retake awp`, `/retake m4`, `/retake ak`, `/retake deagle`, `/retake random` (podržano: m4, ak, awp, scout, famas, galil, mp5/smg, usp, glock, deagle, fiveseven/fn57, elite/dual, p228, random/reset)
- Kupovina (buy meni) je isključena u Retakes/DM režimu; loadout se dobija automatski

### Mix 5v5 queue
- `/mix`, `/mixready`, `/leave`, `/mixstatus`; admin `amx_mix_start` / `amx_mix_cancel`
- ELO snake draft balans, YaPB bot fill do 10, reconnect zaštita 120 s (čuva mesto/tim)
- **Leave kazna**: ako igrač izađe iz aktivnog Mix meča i ne vrati se u 120 s → `-15 ELO` (cvar `csgo_mix_leave_penalty`), cooldown `15 min` (`csgo_mix_leave_cooldown`) i zabrana povratka do kraja meča. Ako tim ostane bez dovoljno ljudi, meč se automatski poništava i **ELO se vraća svim učesnicima na stanje pre meča**. Admin `amx_mix_cancel` takođe poništava aktivni meč uz vraćanje ELO-a.
- ELO native-i u `csgo_ranks`: `csgo_adjust_elo(id, Float:delta)` i `csgo_set_elo(id, Float:value)`.

## CS:GO feel / UX (novo 2026-12-17)
- **Jedinstveni meni**: `M` (bind `menu`), `/meni`, `/menu` otvaraju centralni hijerarhijski meni (`csgo_server_menu`): Igraj/Režim, Profil/Napredak, Kupovina/Oprema, Inventar/Trgovina, Klan/Zajednica, Podešavanja, Info/Pomoć, Admin. Svaka kategorija ima `Nazad`; `0` izlazi. Stari duplikat `/meni` iz `csgo_mode` uklonjen.
- **`/help` / `/pomoc`**: kratak pregled svih komandi u chatu po kategorijama; `csgo_core` više ne otima `/help` za stari skins MOTD.
- **Meni UX 2.0 (2026-12-21):** `Izlaz` je uvek na tasteru **`0`** u svim novim menijima (AMXX perpage 7). `/skins` je sada jedna stranica (Opremi, Nozevi, Kupi, Izvuci, Market, Razmena/Pokloni, Podesavanja); `Opremi skin` prikazuje samo oruzja za koja imas skinove i pamti stranicu posle izbora, a naslov menija pise koje je oruzje (`AWP - izaberi skin`). `/inv` i `/skins` ne zatvaraju meni pri izmeni - odmah se prikazu na istoj stranici sa `> [OPREMLJENO]` markerom. Brze komande: `/skin <oruzje>` (npr. `/skin awp`, `/skin ak`, `/skin m4`, `/skin deagle`), `/nozevi`, `/opencase`, `/buycase`. `/cases` je jedan srpski meni (Novac/Kutije/Kljucevi + Otvori / Kupi kljuc / Moj inventar), bez podmenija. Svi nozevi su u jednoj stavci **`Nozevi`**, sa punim imenom tipa i skina (`Butterfly | Marble Fade`) i citljivim raritetom (`[Izuzetno retko]`).
- **Buy meni v2** (`csgo_buymenu`): srpski meni sa kategorijama (Pištolji, Sačmarice, SMG, Puške, Oprema, Municija), cenama, trenutnim novcem i buy timerom; **Rebuy** pamti prethodnu kupovinu po igraču (`buy` meni stavka + `rebuy` komanda + `/rebuy` / `/ponovi`); kupovina blokirana u DM/Retakes. `/buy` i `/shop` sada otvaraju weapon buy meni (skin shop je `/skinshop`). HE/Molotov/Zeus kupovina ide direktno preko native-a (`csgo_buy_hegrenade`, `csgo_buy_molotov`, `csgo_buy_zeus`) umesto preko `engclient_cmd`, pa radi i kad igrač već ima `weapon_hegrenade`/`weapon_p228` entitet.
- **Granate (CS:GO 4-slot osećaj)**: HE, Molotov, flash i smoke mogu sve četiri istovremeno. Pošto CS 1.6 klijent/engine ima samo 3 grenade klase, HE i Molotov dele `weapon_hegrenade` entitet uz odvojeno stanje (ammo 2 = oba); dok držiš granatu **`R` menja HE ↔ Molotov**, a kupovina Molotova prvo ili HE prvo određuje koji je podrazumevano izabran. Molotov ima posebnu HUD ikonicu i ime preko `sprites/csgo_hud/molo_w*.spr` + `sprites/csgo_xh/mNN_<boja>_v7_molo.txt` manifesta (crosshair v7.4), dok HE zadržava standardnu HE GRENADE ikonicu preko `*_v7_he.txt` manifesta. Zeus se kupuje direktno (native), zamenjuje P228 pistolj ako već postoji; popravljeno je i pucanje kroz zid (Zeus se uvek potroši i ne ispaljuje P228 metak).
- **Floating damage brojevi** (`csgo_hud`, cvar `csgo_hud_floatdamage`): agregirani brojevi štete (-27, -100 HS) kao `env_sprite` digiti na mestu pogotka, vidljivi samo napadaču (AddToFullPack filter), penju se i fade-uju 0.65s; individualni toggle u `/postavke` → „Floating damage brojevi“ (nVault, default ON). Sprites: `sprites/csgo_dmg/d0..9.spr`, `hs.spr` (generiše `tools/gen-dmg-sprites.py`).
- **MVP muzika** (`csgo_sounds`): `kit_*.wav` na kraju runde svira samo stvarnom MVP-u runde (najviše fragova među ljudima, bez TK/botova), ne svima. **MVP runde sada dobija i +1 CS:GO Case** (`csgo_mvp_rewards`).
- **Prevedeno na srpski**: `data/lang/csgomod.txt` `[en]` blok (506 ključeva: core/ranks/clans/accounts/operations/vip/transfer/assist), hardcoded poruke u `csgo_levels`, `csgo_daily`, `csgo_inventory`, `csgo_transfer`, `csgo_dm` menijima, `csgo_buymenu`, `csgo_server_menu`, kao i MOTD fajlovi `motd/vip_en.txt`, `svip_en.txt`, `ranks_en.txt`, `skins_en.txt`. `amx_client_languages 0` (svi vide srpski), stock scroll/center poruke zamenjene srpskim.
- **Postavke** (`/postavke`): Ruka (Desna/Leva), FOV 68/90, Kill flash, Floating damage brojevi; čuva se u nVault, primenjuje na join.
- **Zvukovi** (`/zvukovi`, `csgo_sounds` v2.0): CS:GO hit feedback - **telo** = CS:GO `flesh_impact_bullet1-3` (tup udarac, ne zvoni kao headshot), **helmet headshot** = CS:GO `bhit_helmet-1` dink, **headshot bez helma** = CS:GO `player/headshot1-2`, **kill confirm** = CS:GO Arms Race UI blip (samo za body kill; headshot kill ne dobija dodatni kill zvuk). Hitgroup se čita iz `Ham_TraceAttack` PRE hooka (`TR_iHitgroup` 1-7 provereno; debug `csgo_sounds_debug 1` loguje u `hitdebug.log`). Round start, bomb i MVP muzika po kategorijama po igraču.
- **Crosshair** (`csgo_crosshair` v7.4, `/crosshair`): 20 pro stilova × 8 boja (sheet spriteovi `sprites/csgo_xh/sheet_<boja>.spr` + 480 HUD manifesta `mNN_<boja>_v7[_he|_molo].txt` na FastDL-u) + „Native CS 1.6“ (`cl_crosshair_*` cvari). Radi na vanilla CS 1.6 klijentu: plugin šalje `WeaponList` sa stvarnim weapon id-om i imenom manifesta za aktivno oružje (snajperi awp/scout/g3sg1/sg550 zadržavaju standardni scope), drži FOV 89 + `HIDEHUD_CROSSHAIR` (sklanja proceduralni crosshair) i odloženom `CurWeapon` porukom (0.15 s) prikazuje „zoom“ sprite iz manifesta; `crosshair 1` drži static/zoom sprite uključenim, a prethodnom oružju vraća standardno ime da HUD izbor oružja radi. `_he` manifest nosi HE GRENADE panel/ikonicu, `_molo` nosi custom Molotov bottle ikonicu (i za neaktivni grenade slot u HUD selectoru); klijentske komande tih manifest imena se preusmeravaju na `weapon_hegrenade`.

## LAN balans i nagrade (2026-12-20)
Cilj: bez grindovanja za društvo na LAN-u (2-6 ljudi + botovi), sve nagrade rade i za male grupe:
- **Novac:** kill `1.00 EUR` (+`0.40` HS), bot multiplier `1.0` (bot kill = pun reward), round win `1.50 EUR`, plant/defuse/hostage `4.00 EUR`. Minimum za nagrade `csgo_min_players 1` (filter humans `3`) - ranije je trebalo 4 coveka pa nagrade nisu radile u maloj ekipi.
- **Daily `/daily`:** random **1-100 EUR** (uniformno, bez adaptive mnozitelja); streak: svaki 2. dan `+1 kutija`, svaki 7. dan dodatna `+1 kutija`; 24h cooldown.
- **MVP:** MVP runde (realan igrac sa najvise fragova u rundi, bez botova/TK) `+1 CS:GO Case` (`csgo_mvp_rewards`); MVP mape `+2 kutije + 10 EUR` (`csgo_ranks`).
- **Leveli:** kriva `25*N*(N-1)` (duplo brze), XP: kill `20` (+`10` HS, vazi i kad je meta bot), round win `20`, MVP `20`, plant/defuse `30`, assist `10`, damage `1 XP / 100 dmg` (i za bot mete). Svaki nivo `+1 kutija`, neparni nivo dodatno `+3.00 EUR` i `+25 XP`.
- **Misije:** dnevno `15` killova (20 scrap + 40 XP + 1 kutija), `5` HS (15 scrap + 30 XP), `2` bomb akcije (15 scrap + 30 XP); nedeljno `75` killova (100 scrap + 150 XP + 2 kutije), `25` HS (75 scrap + 100 XP + 1 kutija).
- **Kutije / kljucevi / draw:** jedan univerzalni **CS:GO Case** i jedan univerzalni kljuc (`csgo_case_key_price 1.00 EUR`); pri restartu se stare zalihe (case_type 0/1/2) automatski sabiraju u tip 0 (SQL migracija). Svih 390 skinova ima pravu CS:GO rarity (Consumer 1 ... Covert 6, nozevi 7; Howl/Contraband -> Covert 6); case roll bira po tezini skina (`rarityWeights`) pa su priblizni odds **Obicno ~5%, Neuobicajeno ~30%, Retko ~37%, Mitsko ~16%, Legendarno ~8%, Drevno ~2.7%, Noz ~1%**, a **Printstream je ~64x redji od Safari Mesh-a**. Duplikati su dozvoljeni (unlimited kopije, stack `xN` u inventaru). Random skin draw sansa `40%` (SVIP `45%`) i cene u `csgo_skins.ini` prepolovljene.
- **Welcome pack (`csgo_welcome`):** novi igrac (prvi put u `csgo_data`) dobija `5 EUR + 2 kutije + 2 kljuca + 50 scrap`.
- **Ranks:** `csgo_ranks_unranked_kills 25` (ranije 100).
- Cvarovi su u `server.cfg` / `configs/csgo_mod.cfg`.

## Bunnyhop (FPS-independent, 2026-12-21)
- **ReGameDLL:** `sv_autobunnyhopping 1` (auto re-jump dok se drzi jump - nema landing-frame/FPS timinga) i `sv_enablebunnyhopping 1` (ne cropuje brzinu pri skoku).
- **Plugin `csgo_bhop` v1.0:** na svaki uspesan chain hop (jump sa zemlje dok se drzi jump, prethodni hop unutar `csgo_bhop_chain_window 1.5s`, brzina >= `csgo_bhop_minspeed 140`) dodaje fiksni **`csgo_bhop_boost 18.0`** horizontalne brzine u pravcu kretanja - nezavisno od FPS/frametime-a. Tvrdi cap **`csgo_bhop_maxspeed 800.0`** (ni high-FPS strafe ne moze preko). Botovi/HLTV su izuzeti; boost se resetuje na smrt/disconnect.
- Cvarovi: `csgo_bhop_enabled`, `csgo_bhop_boost`, `csgo_bhop_maxspeed`, `csgo_bhop_minspeed`, `csgo_bhop_chain_window` (u `server.cfg`).
- **Default mapa:** `de_dust2` (`start_public.bat` / `start_local.bat`); `de_dust2` je dodat i u `mapcycle.txt` (34 mape), `maps.ini` i mapvote pool (20 mapa).

## Registracija metaka i spray (novo 2026-12-17)
- **Hitreg optimizacija — server** (LAN tuning 2026-12-21): `server.cfg` drzi `sv_unlag 1`, `sv_maxunlag 0.5`, `sv_unlagpush 0.0`, `sv_unlagsamples 1` (najtacniji unlag na LAN-u), `sv_maxupdaterate 101`, `sv_rehlds_movecmd_clamp_interp 1`, `sv_force_ent_intersection 0` (default; ne diramo SOLID_SLIDEBOX collide), `sv_usercmd_custom_random_seed 0` (LAN WYSIWYG - server koristi klijentski spread seed pa se vizuelni pogoci poklapaju sa server hitregom) i `mp_flymove_method 1` (ReGameDLL fix za parasitic collisions na zakrivljenim povrsinama pri high FPS). `sys_ticrate 1000`.
- **Hitreg optimizacija — klijent** (`csgo_hitreg` v2.3): na join-u i spawn-u automatski salje mrezna podesavanja `rate 100000`, `cl_updaterate 101`, `cl_cmdrate 101`, `ex_interp 0.01`, `cl_lc 1`, `cl_lw 1`; u userinfo-u forsira `cl_lc/cl_lw = 1` da ReHLDS lag kompenzacija uvek radi. Na join-u automatski ukljucuje i VSync: `gl_vsync 1` (`csgo_hitreg_vsync_autoconfig 1`), pa je FPS ogranicen osvezavanjem monitora - bez unlimited FPS-a (niza/stabilnija reakcija igre; postavi cvar na 0 da iskljucis). Ne forsira `fps_max`/`fps_override`. Cvarovi: `csgo_hitreg_enabled`, `csgo_hitreg_autoconfig`, `csgo_hitreg_vsync_autoconfig`, `csgo_hitreg_ex_interp` (0.01), `csgo_hitreg_hint`; igracki vodjic `say /hitreg`, rucno ponovno ukljucivanje VSync-a `say /fps`.
- **Hitreg optimizacija — hot path**: `csgo_physics` `FM_TraceLine` izlazi pre native poziva kad nema shootable entiteta / nije bullet trace / nije živ igrač, distanca do keša se poredi bez `sqrt` (28²); `csgo_cs2smoke_v2` `FM_TraceLine` ima brojač aktivnih dimova (`g_C_ActiveCount`) i rane izlaze (`conditions & 1`, `id` opseg, keširan `get_gametime`/`grow`), pa ne radi ništa kad nema dima; `csgo_core` `UpdateClientData` je uklonio dupli `get_pdata_int` po klijentu po snapshot-u.
- **CS:GO-like spray patterni v3** (`csgo_spray.amxx`): 15 oružja — AK-47, M4A1, AUG, SG 552, FAMAS, Galil, **SG 550, G3SG1** (dodate auto-sniper puške), M249, P90, MP5 Navy, MAC-10, TMP, UMP-45, Glock-18 — svako ima 30-metni kumulativni keyframe pattern (vertikalno penjanje + prepoznatljiva levo-desno zmija, CS:GO-like). Podrazumevano **lakše za početnike**: `csgo_spray_vertical_scale 0.85`, `csgo_spray_horizontal_scale 0.65` (postavi oba na `1.0` za pun recoil), `csgo_spray_strength 1.0`, reset serije `csgo_spray_reset_time 0.40s`; prvi metak nove serije je čist (zaostali recoil se briše na prelazu pauze/deploy-a). `csgo_spray_patterns.ini` podržava override keyframe-a po oružju (`weapon_xxx <metak 1..30> <pitch> <yaw>`, pitch negativno = gore, yaw pozitivno = desno); reload na promeni mape/restartu. `/sprayguide` ispisuje efektivne vrednosti po metku + crta tačke ispred igrača (sada ispravno orijentisane: gore/desno), `/spray` prikazuje status, `csgo_spray_trainer 1` daje beskonačnu municiju + HUD, admin RCON `csgo_spray_status` ispisuje sve pattern-e.

## Anti-Cheat (WH + aimbot)
Plugin `csgo_anticheat.amxx` (v1.0), log detekcija u `addons/amxmodx/logs/csgo-anticheat.log`; RCON dijagnostika `csgo_ac_status` i `csgo_ac_checkvis <#host> <#target>`.
- **Wallhack blocker (network-level, vanilla CS 1.6 klijent)**: `FM_AddToFullPack` post hook izbacuje žive protivnike iz snapshot-a klijentu kada nisu vidljivi — LOS se proverava kroz 3 tačke (glava/oci, centar tela, noge) preko `EngFunc_TraceLine` (uključeni su i brush entiteti, ne samo world). Klijent ne dobija entitet/origin igrača iza zida, pa ESP/box/chams WH nema šta da crta; timski drugovi, sopstveni igrač, mrtvi/spectator i HLTV ostaju normalni. LOS se kešira po paru `(host, target)` (`csgo_ac_vis_interval`, default `0.04s`) da TraceLine ne optereti tick; na oštrom izlasku iza ugla protivnik se može pojaviti do ~40ms kasnije (smanji na `0.02` za responsivnije uz malo više CPU). Sniper scope i hitreg ostaju netaknuti (server-side hit detekcija ne zavisi od fullpack-a).
- **Aimbot detekcija**: `FM_CmdStart` beleži istoriju pogleda po usercmd-u; na svakom pogotku (`Ham_TraceAttack` post, DMG_BULLET, enemy, distanca ≥ `csgo_ac_snap_min_distance`) računa se efektivni pogled (`v_angle + punchangle`, pa recoil/spray ne pravi lažne snapove) i ugaona greška prema glavi/centru mete:
  - **tick snap**: skok pogleda ≥ `csgo_ac_snap_tick_angle` (18°) u jednom usercmd-u + greška ≤ `csgo_ac_snap_tick_error` (1.2°) → `csgo_ac_snap_tick_points` (45) poena; combo bonus (`csgo_ac_snap_combo_bonus`, 18) ako je prethodni tick snap u `csgo_ac_snap_combo_time` (10s).
  - **window snap**: skok ≥ 25° u ~100ms prozoru + greška ≤ 1.8° → 12 poena (hvata sporije/postepne aimbot snapove).
  - **WH+aimbot invisible tracking**: `TaskAcMonitor` (10 Hz) traži najbližeg protivnika u uskom uglom konusu; ako je meta **nevidljiva** (iza zida) i igrač je 0.8s+ prati tako što mu se pogled okreće ≥ 12° sa malom greškom (≤ 4°) → 100 poena (cooldown 6s). Obično pre-aimovanje kroz zid/ugao ne prolazi jer se zahteva praćenje kretanja mete.
  - **Visible perfect-lock tracking**: smooth/visible aimbot (mali FOV, koji ne pravi veliki snap) se hvata ako igrač 2s+ drži pogled unutar 1.2° od glave/grudi **vidljivog** protivnika dok se meta pomera ≥ 180u i igrač je prati okretanjem pogleda ≥ 15° → 35 poena (`csgo_ac_lock*` cvarovi, cooldown 15s).
  - Poeni se troše 1 poen na `csgo_ac_decay_interval` (15s); prag `csgo_ac_score_limit` (110) → akcija `csgo_ac_action` (`0` log-only, `1` kick, `2` ban). Ban je podrazumevano trajan (`csgo_ac_ban_minutes 0`), `banid + writeid` (SteamID) i `addip + writeip` (`csgo_ac_ban_ip 1`; IP se automatski banuje i ako klijent nema validan SteamID, npr. `STEAM_ID_LAN`; ako više igrača deli isti javni NAT IP, postavi `csgo_ac_ban_ip 0`). Admini sa `ADMIN_IMMUNITY` flagom su izuzeti (`csgo_ac_immunity 1`), botovi/HLTV se ne detektuju.
  - Napomena: pošto je CS 1.6 klijent stari vanilla klijent, serverski anti-cheat ne može 100% sprečiti injektovane privatne cheatove kao client-side kernel AC; WH je blokiran na nivou mrežnih podataka (najjače što server može), a aimbot se detektuje statistički i kažnjava kick/ban. Za maksimalnu zaštitu držati pragove na defaultima i pratiti `csgo-anticheat.log`.

## Ostali aktivni modovi i sistemi
- **Ekonomija** (`csgo_economy`): escalating loss bonus, kill rewards, plant/defuse bonus, halftime swap, overtime MR3
- **Warmup / Match flow** (`csgo_match`): `/ready`, match point najava, top-3 summary na kraju mape
- **Knife runda** (`csgo_roundinfo` v1.1): posle noževe runde uvek ide kompletan engine reset (`sv_restart 1` / `swapteams`) — timski skor **0:0**, novac na `mp_startmoney` ($800), fragovi/deaths se resetuju; noževa runda se ne računa u ekonomiju, match history ni statistiku (`csgo_round_knife_active` ostaje 1 do prve prave runde). Pobednik bira stranu (ostani/promeni) sa timeoutom 3 s; timeout, ESC ili disconnect = ostani + reset.
- **Map vote** (`csgo_mapvote` v1.3): `/rtv` (60% glasova) i glasanje na kraju mape, `engine_changelevel`; pool od **19 mapa** (8 postojećih + 11 iz CSBTE Lite paketa), po glasanju se nasumično bira **7 kandidata** (`VOTE_CHOICES 7`)
- **Match history** (`csgo_matchhistory`): tabele `csgo_matches` / `csgo_match_players`, samo računati mečevi (Klasika/Mix/Retakes; bez warmupa, noževe runde, DM-a, botova/HLTV-a); čuva i diskonektovane učesnike preko snapshot-a i na `server_changelevel`; `/lastmatch`, `/matchhistory`, `/mecevi`
- **Fair-play** (`csgo_fairplay`): lični `/mute` meni (nVault), `amx_gag`/`amx_ungag`, admin `/kazni` meni (gag/slay/kick/ban + istorija), `csgo_punishments` tabela, spam/CAPS filter, team damage/TK slay/kick, i **`csgo_web_punish`** console komanda za web admin panel (target `#userid` ili ime, akcije gag/ungag/slay/kick/ban, upis admin imena)
- **Misije** (`csgo_missions`): `/misije` dnevne/nedeljne misije -> scrap/XP/kutije (LAN balans: 15 kill/5 HS/2 bombe dnevno, 75 kill/25 HS nedeljno); **Daily** `/daily` (random 1-100 EUR + kutija za streak); **Levels** XP 1-100 (`csgo_add_xp` native, svaki nivo daje kutiju, XP vazi i za kill bota)
- **Klanovi**: `/clan` meni, banka (atomski `clan_bank_commit`), nivoi, aplikacije, ratovi (progres killova automatski u igri)
- **Skinovi / kutije / craft / trade / market**: 390 zvanicnih CS:GO skinova sa realnim rarity tierovima (1-7; Howl/Contraband kao Covert 6), jedan univerzalni **CS:GO Case** + univerzalni kljuc (`1.00 EUR`), unlimited duplikati u inventaru (`xN`), svi nozevi spojeni u jednu `Nozevi` stavku sa punim imenom tipa/skina, scrap crafting (3x scrap) / trade-up (5->1), P2P trejd (atomski commit + ledger), market (5% provizija); agent modeli (`/agent`, samo realni CS:GO agenti), team nozevi
- **HD assets**: CS:GO zvukovi (`csgo_hd_sounds` v1.2, pravi 44.1 kHz CS:GO originali u `sound/csgohd2/`), agent modeli i granate/C4 viewmodeli (`csgo_hd_assets`), clean sniper scope spriteovi, CS2 smoke v2
- **Team noževi** (`csgo_team_knives` v1.1): CT dobija `M9 Bayonet | Doppler` (skin id 94), T dobija `Karambit | Fade` (skin id 84); session-only default (ne upisuje se u inventar/bazu), poštuje ručno opremljen custom nož. Proverava se na spawn-u **i na svakom deploy-u `weapon_knife`** (novi igrač, team switch, knife runda, `swapteams`), sa retry dok se skinovi ne učitaju; log u `logs/csgo-team-knives.log`, RCON `csgo_knife_status`.
- **Agent modeli**: CT `csgohd_sas`, `csgohd_urban`; T `csgohd_arctic`, `csgohd_leet`, `csgohd_terror`

## CSBTE Lite import (2026-12-19)
Iz starog CSBTE Lite paketa (`Desktop\counter retard`, samo asseti/pluginovi, bez pokretanja njegovih `.exe`/`.dll`) preuzeto je i prilagođeno za ReHLDS/AMXX 1.10:
- **11 novih mapa** (+ zavisnosti, `.nav`/`.txt`/overview i prilagođeni `.res` koji zadržava samo resurse koji postoje na serveru): `de_safehouse_csgo`, `de_vertigo_go`, `css_train_go`, `csg_office`, `csg_office_night`, `css_dust2winter_go`, `de_cpl_fire`, `de_cpl_mill`, `de_cpl_strike`, `fy_pool_day_go`, `awp_india_nav72_go`. `mapcycle.txt` i `maps.ini` sada imaju **33 mape**. Za `fy_pool_day_go` i `awp_india_nav72_go` kopirani su i WAD-ovi (`fy_pool_day_go.wad`, `awp_india_go.wad`) u `cstrike/` i FastDL i dodati u `.res`; kod `awp_india_nav72_go` rešen je typo `samlldome.mdl` i skybox (`skydust*` → `dust*`), a `de_safehouse_csgo` dobio `sprites/xsmoke1.spr`.
- **HD zvukovi** (`csgo_hd_sounds` v1.2): 136 stock→CS:GO remapova u `sound/csgohd2/` (oruzja, C4, granate, molotov, koraci, player hit/death, spray) + 119 zvukova za CS2 viewmodele (`sound/weapons/cs2_*`, `weapons/csgo/awp/*`, butterfly/talon/ursus, taser, movement...) preko `precache_generic` (ne troše 512 sound slotova). **2026-12-20:** svi `csgohd2` i `cs2_*` fajlovi zamenjeni pravim CS:GO 44.1 kHz (stereo gde postoji) originalima iz `sourcesounds/csgo` umesto starog 22 kHz mono downmixa; `csgo_skins.ini` modeli se precache-uju samo jednom po modelu.
- **Hit zvukovi** (`csgo_sounds` v2.0): telo/helmet/headshot/kill su razdvojeni (vidi gore); fajlovi su u `sound/csgohd2/hits/` (`body1-3`, `helmet`, `headshot1-2`, `kill`) i `csgohd2/sfx/c4_initiate.wav`.
- **Grenade callouts** (`csgo_grenade_callouts` v2.0, `configs/grenade_callouts.ini`): na bacanje flash/HE/smoke/Molotov tim čuje CS:GO radio glas (`radio/grenades/*.wav`, CT/T), a u chatu `[RADIO] Ime: poruka` (srpski ASCII, 3 varijante po tipu). Molotov se prepoznaje preko `csgo_was_molotov_throw()` native-a iz `csgo_molotov`; botovi ne spamuju (`csgo_callouts_bots 0`), cvar `csgo_callouts_enabled 1`.
- **Preskočeno**: stari `custom_crosshair.sma` (samo `HideWeapon` bit + `Crosshair` native toggle; naš `csgo_crosshair` v7.4 je napredniji), duplikati za nades/inspect/physics/shorthrow/skins, metahook klijentski pluginovi i kompajlirani CSBTE `.amxx` bez izvornog koda.

## Web panel (`http://192.168.0.22/csgo/`)
Izvorni kod u `web/` (deployed kopija `C:\xampp\htdocs\csgo\`, lokalni `config.php` se ne commituje). PHP 8.5 + MySQL `csgo_web` (SELECT-only) + UDP A2S/RCON prema serveru.

Stranice:
- **Pregled** (`index.php`): live server status (A2S_INFO + A2S_PLAYER) sa automatskim AJAX osvežavanjem na 15 s (`api.php`, `app.js`), lista ljudi na serveru, top ELO, poslednji mečevi, statistika baze
- **Igrači** (`players.php`): pretraga po imenu/SteamID-u, tabela sa ELO/levelom/killovima/vremenom
- **Profil** (`player.php`): ELO/rank/globalna pozicija, level + XP progress, novac/scrap, match statistika (K/D, ADR, HS%, MVP, win rate), **ELO graf kroz vreme** (SVG), forma poslednjih 10 mečeva (W/L), klan link, istorija mečeva, inventar, kazne
- **Rang liste** (`leaderboards.php`): tabovi ELO, Killovi, ADR, Headshot %, MVP, Vreme, Niz pobeda
- **Uporedi** (`compare.php`): dva igrača — uporedna statistika sa highlight boljim vrednostima, dual ELO graf, forma, zajednički mečevi
- **Mečevi** (`matches.php`, `match.php`): filter po režimu/mapi, paginacija, detaljan scoreboard meča sa ELO promenama
- **Klanovi** (`clans.php`, `clan.php`): lista klanova (level/banka/članovi/killovi/pobede/aktivni ratovi), detalji klana (članovi sa ulogama i ELO, banka, statistika, aktivni i najavljeni ratovi sa progresom)
- **Admin panel** (`admin.php`): prijava (session + CSRF + rate limit, `admin_users` bcrypt hash u `config.php`), live RCON `status` lista igrača (auto-refresh 8 s), akcije **gag 10/60, ungag, slay, kick, ban 30 min / trajni** preko `csgo_web_punish`, istorija kazni, poslednji mečevi, pregled logova (`AMXX` i `Server` folderi, tail 250 linija)
- Admin nalog u lokalnom configu: `admin` / `CsgoAdmin-2026!` — **promenite lozinku** u `C:\xampp\htdocs\csgo\config.php` (i `web\config.php`) i stavite svoj `password_hash()`.

## Tooling
- `tools/deploy-local.ps1` — kompajlira sve pluginove, sync FastDL (`hlds/cstrike` → `C:\xampp\htdocs\cstrike`) i web panel (`web` → `C:\xampp\htdocs\csgo`, čuva lokalni `config.php`), backup baze, restartuje server preko WMI `Win32_Process.Create` (detached, preživljava izlaz skripte). Opcije: `-SkipCompile -SkipSync -SkipBackup -NoRestart`
- `tools/backup-db.ps1` — mysqldump `csgo_mod` + kopija `secret.cfg` u `backups/` (rotacija 14); scheduled task `CS16-DailyBackup` u 05:00 (trenutno Interactive only — ne radi ako niko nije prijavljen; za SYSTEM treba admin)
- `tools/send-rcon.ps1` — RCON komande lokalnom serveru (challenge handshake)
- `tools/rotate-logs.ps1` — arhivira velike logove pre starta
- `tools/gen-sprites.py`, `tools/gen-dmg-sprites.py` — generatori crosshair sheetova i 480 HUD manifesta (`_v7`, `_v7_he`, `_v7_molo`), smoke spriteova, Molotov HUD ikonica (`sprites/csgo_hud/molo_w*.spr`) i damage-digit spriteova (GoldSrc SPR v2, pure Python)
- `hlds/cstrike/addons/amxmodx/scripting/compile_all.bat` — kompajlira sve `.sma` u `plugins/*.amxx` (77/77, 0 warning; AMXX compiler 1.10.0.5490)
- `hlds/start_public.bat` / `start_local.bat` — čekaju MySQL (3306) i Apache (80), rotiraju logove, HLDS se vrti u watchdog petlji (`/HIGH`, `-heapsize 131072`, `+sys_ticrate 1000`, default `de_dust2`)

## Tick / performanse — važno
Raniji `bench.log` “spike ~90 ms” nalaz je bio **merenje AMXX repeating task callback jitter-a** (`set_task(1.0, ...)` povremeno kasni ~90 ms), a **ne stvarnog engine tick-a**. Provereno 17.12.2026. na punom serveru (65 pluginova + YaPB botovi, pre dodavanja `csgo_hitreg`) preko `server_frame()` forward-a (stvarni frame delta):
- `avg ≈ 1.44–1.60 ms` (~625–695 FPS), `max ≈ 3.8–5.2 ms` posle učitavanja mape, **0 frame spike-ova > 20 ms** kroz period gde su stari task-probe prijavljivale 90 ms.
- Jedini veliki frame delta je očekivan map load (`~0.8 s` + `0.25 s` pri ulasku na mapu).
- Zaključak: nema OS/Windows scheduler tick spike-a koji bi kvario hitreg; prethodna hipoteza o “OS-level spike” je oborena. `sys_ticrate 1000` ostaje, `+sys_ticrate` na ovoj mašini daje stabilnih ~550–700 FPS.

## Poznati problemi / napomene
- **Web admin**: podrazumevana lozinka je objavljena u README-u radi prvog pristupa — obavezno je promeniti u `config.php` (bcrypt hash). Admin panel je namenjen LAN/lokalnom pristupu; ako se izlaže javno, staviti iza HTTPS reverse proxy-ja i dodatne zaštite.
- **Dnevni backup**: scheduled task `CS16-DailyBackup` radi samo dok je korisnik prijavljen (Interactive); za non-interactive/SYSTEM je potreban admin privilegije.
- **XAMPP hardening (opciono)**: MySQL `root` nalog bez lozinke i XAMPP dashboard/phpMyAdmin su dostupni lokalno; preporuka je postaviti root lozinku i ograničiti dashboard/phpMyAdmin na `127.0.0.1`.
- **CRC mismatch warningi** za engine/server su normalni uz ReHLDS/ReGameDLL.
- **Testiranje sa ljudskim klijentom**: Mix leave kazna, Retakes loadout meni, floating damage brojevi, MVP muzika, web admin kazne i ostalo su kompajlirani, boot-ovani i DB/RCON/bot testirani. Live na Steam CS 1.6 klijentu (18.12.2026) potvrđeni su: crosshair meni (stil/boja/reset + custom sprite), buy meni i native kupovina HE/Molotov/Zeus, 4-granate + `R` zamena HE ↔ Molotov sa Molotov HUD ikonicom u weapon selectoru (i HE GRENADE ikonicom), Zeus kupovina/selekcija/pucanje, knife-round izbor strane (ostani/switch + reset 0:0/$800) i team noževi (T Karambit Fade / CT M9 Doppler). Preporučen je live test sa 2+ ljudska klijenta za Mix/Retakes mečeve pre javnog puštanja.
- **FastDL IP**: `sv_downloadurl` i web link koriste LAN IP `192.168.0.22` (ako se LAN IP promeni kroz DHCP, ažurirati `sv_downloadurl` u `server.cfg` i `server_public_ip` u `config.php`, inače klijent ne može da skine fajlove sa Apache-a i padne na spori UDP download sa servera).
- **Mape**: `csgo_cobblestone`, `cs_agency_csgo` i `css_cbble` su uklonjene iz `maps/`/pool-a jer prelaze GoldSrc limit od 512 precache modela (`cs_agency_csgo` 265 brush + 22 mdl, `css_cbble` 258 brush modela + naši plugin modeli); velike CS:GO mape zahtevaju `-heapsize 131072`.
- **FastDL cache**: GoldSrc klijent ne prepisuje fajl koji već postoji pod istim imenom, pa je HD sound pack prebačen na novo ime foldera `sound/csgohd2/`. Ako nekom postojećem igraču ostanu stari `cs2_*` zvukovi u `cstrike_downloads\sound\weapons\`, neka obriše taj folder (ili ceo `cstrike_downloads\sound`) i reconnectuje se.
- **`tools/jhlmv/`**: lokalni HLMV alat je gitignored (nije deo server repo-a).

## Logovi / debugging
- AMXX logovi: `hlds/cstrike/addons/amxmodx/logs/` (`Lyyyymmdd.log`, `csgo-error.log`, `csgo-admin.log`, `csgo-transfer.log`, `csgo-inventory.log`)
- Server logovi: `hlds/cstrike/logs/L*.log` (i arhive u `hlds/logs/`); `-condebug/qconsole.log` je uklonjen jer je rastao do 725 MB
- Kompajliranje pojedinačnog plugin-a:
  ```
  cd hlds\cstrike\addons\amxmodx\scripting
  amxxpc.exe csgo_naziv.sma -o..\plugins\csgo_naziv.amxx
  ```
- RCON/konzola: `amx_plugins`, `amx_rezim <0|1|2>`, `amx_mix_start`, `amx_mix_cancel`, `amx_mapvote`, `amx_gag`, `amx_ungag`, `csgo_warmup_cancel`
