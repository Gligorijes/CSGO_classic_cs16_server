# ROADMAP — "CS:GO Remake" spektakl za CS 1.6

> Cilj: server koji u *feel-u* (registracija metaka, sprej) nadmašuje 128-tick
> lan servere iz pre-FaceIt ere, uz CS:GO audio-vizuelnu polirа — i sve to
> **bez degradacije feel-a** kada se doda puno modova (tipični problem modovanih servera).

Stanje prije početka (catch-up):
- ReHLDS 3.15 + steam_legacy base, ReGameDLL, Metamod-r, AMXX 1.10 (5490), YaPB botovi,
  MySQL (XAMPP) za CS:GO mod, Apache FastDL.
- Modovi već postoje: Klasika / DeathMatch / Retakes (`csgo_mode.amxx`),
  `csgo_roundinfo`, `csgo_qol`, O'Zone CS:GO mod (core/ranks/clans/accounts/skins/stattrak/vip/zeus/molotov/smoke/physics).
- Asseti: 49 CS:GO mapa, CS:GO v2 modeli/skinovi, crosshair spriteovi (8 boja, 2 veličine),
  headshot zvukovi, c4 beepovi.
- Kompajler (amxxpc.exe) NIJE bio u repou, plugins/ prazan -> sve lokalno.

---

## STATUS

| Faza | Status |
|---|---|
| 0 Build pipeline | ✅ **GOTOVO** — amxxpc 1.10.0.5490, `compile_all.bat`, **50/50 kompajlirano**, boot + RCON test |
| A Hitreg | ✅ **GOTOVO** — A1 bench, A2/A3 audit+fixovi, A4 ReHLDS cvars, A5 motd; mereno: pluginи ne degriraju tick |
| B Spray | ✅ **v2 GOTOV** — config patterni, trainer, range vizualizacija; čeka user test |
| 1 Zvuk | ✅ **v1 GOTOV** — hitmarker/HS ding/kill confirm + /zvukovi meni |
| 2 HUD | ✅ **v1 GOTOV** — killfeed+streak, damage indikator, skor HUD |
| 3 Crosshair | ✅ **v1 GOTOV** — /crosshair meni (velicina/boja), nvault |
| GDD fixovi | 🔄 **U TOKU** — paket 1-3: accounts race+hash, StatTrak sistem, clans fee, assist/revenge economy, molotov/smoke cleanup |
| GDD novi moduli | ✅ **SVI GOTOVI** — daily, levels, cases, trade, craft, inventory (59/59 cisto, boot-verifikovano) |
| CS2 Smoke apiksimacija | ✅ **GOTOVA** — csgo_cs2smoke (persistentni klaster + bullet interakcija) |
| Web GUI (faza 6) | ✅ **v1** — MOTD /invweb; pravi web kasnije |

### Ključni nalaz FAZE A (izmereno)
- **Plugin kôd NE degradira tick** (A/B: aktivni vs pauzirani = isti jitter)
- ~97ms periodični stallovi (~45s) postoje i na **praznom serveru** →
  engine/OS nivo; mitigation: HIGH prioritet ✅ + test na dedikovanoj kutiji ⏳
- `sv_force_ent_intersection 1` + `sv_usercmd_custom_random_seed 1` uključeni (ReHLDS)

---

## FAZA A — Registracija metaka: "bolje od bilo kog lan servera" ⭐ GLAVNI CILJ

Teza: u Gold engineu hitreg ZAVISI OD: (1) tickrate + uravnotežen frame budget,
(2) koliko plugin/engine koda blokira u jednom frame-u, (3) mrežna podešavanja,
(4) doslednost hitbox/damage logike. sys_ticrate 1000 već imamo — sada se
**branzi** da ništa ne kvari feel i da se izvuče maksimum.

| # | Zadatak | Rezultat |
|---|---|---|
| A1 | **Benchmark/merenje**: napraviti merni toolkit — tick profiler (variance tick time-a, min/max/avg), hit-rate merenje u bot mečevima (Ham_TakeDamage vs. pogodak), ping simulator opciono | brojevi pre i posle |
| A2 | **Audit teškog koda**: proći sve custom plugine, naći blokirajuće petlje po frame-u (HUD refresh, think hookovi, spawn scan na spawnu svih igrača u istom tiku), premestiti u set_task sa proverom vremena | izveštaj + fix |
| A3 | **Frame budgeting**: rasporediti posao po tikovima (min 1ms budzet), izbegati spike u Round_Start (DM/Retakes teleport scan) | smooth tick |
| A4 | **Net tune**: `sv_maxrate/updaterate`, ReHLDS `sv_clockwindow` i slični engine cvars — proveriti šta ReHLDS/ReGameDLL nude; dokumentovati finalno | server.cfg |
| A5 | **Klijentski vodič**: motd/poruka sa preporučenim `ex_interp 0.01`, `cl_updaterate 101`, `cl_cmdrate 101`, `rate` — hitreg zavisi i od klijenta; ne možemo forsirati, al možemo voditi | automatska poruka |
| A6 | **Test scenariji**: (a) prazan server bench, (b) 16 botova, (c) 16 botova + svi modovi aktivni — merenje iz A1 | poređenje |

**Javni claim**: server sa vecim brojem aktivnih modova NE SME imati gori hitreg
nego prazan — merimo i dokazujemo.

---

## FAZA B — Valorant-stil sprej (recoil koji se uči) ⭐ DRUGI CILJ

| # | Zadatak | Rezultat |
|---|---|---|
| B1 | `csgo_spray.amxx` — **deterministički recoil pattern po oružju** (Valorant: uglavnom vertikalan + predvidiv horizontalni), kontrolisani punchangle umesto random | sprej koji se uči |
| B2 | Pattern data: tabele po oružju (AK/M4/AWP ne dira se, SMG-ovi...) u configu `scripting/configs` ili u kodu | balansirano |
| B3 | `csgo_spray_range.amxx` — **trening zona** (mapa sa metama, HUD prikaz pattern-a, broj pogodaka u centar, " Spray Trainer" kao Valorant range) | trening |
| B4 | Cvarovi: `csgo_spray_enabled`, `csgo_spray_pattern_*`, trainer `csgo_spray_trainer` | konfigurabilno |

---

## FAZA 1 — Zvucna polirа: `csgo_sounds.amxx` ⭐⭐⭐

Hookovi: `Ham_TakeDamage` (hit/kill/headshot), `DeathMsg`, bomb/round logeventovi, `csgo_user_assist`.
Zvukovi: hitmarker, HS ding (postojeći `headshot1-3.wav`), kill confirm, bomba
(plant/defuse/explode/beep poslednjih 10s), runda start/end + fanfara, MVP/streak, DM.
Cvars: `csgo_sounds_*` po kategoriji + per-igrac toggle `say /zvukovi` (nvault).
Novi audio u `cstrike/sound/csgo/` + **FastDL obavezno**.

## FAZA 2 — HUD & killfeed: `csgo_hud.amxx` ⭐⭐⭐
Rank/XP HUD (native `csgo_get_current_rank_name`), CS:GO killfeed (strelac-žrtva-oružje,
boje streakova, HS ikonica), damage indikator, T vs CT skor HUD. Cvars `csgo_hud_*`.

## FAZA 3 — Crosshair & viewmodel ⭐⭐⭐
`csgo_crosshair.amxx` — `say /crosshair`: spriteovi VEC POSTOJE (`csgo_crosshair_32/64-*.spr`),
veličina/boja/stil (static/dynamic/dot), nvault per-player.
`csgo_viewmodel.amxx` — CS:GO viewmodel pozicije + FOV, integracija sa postojećim physics/inspect.

## FAZA 4 — Prezentacija meča: `csgo_match.amxx` ⭐⭐
Warmup fazа, knife-round integracija (već u roundinfo), match point/overtime najave,
top-3 ekran na kraju mape.

## FAZA 5 — Postavke & UX ⭐⭐
`say /postavke` — jedan meni za sve (zvuk, HUD, crosshair, DM loadout), svi toggleovi u nvault,
unosi u `csgo_menu.ini`.

## FAZA 6 — QA, dokumentacija, commit
Kompajliranje celog paketa, lokalni test (start_local.bat, botovi), FastDL sync provera,
`README.md` ažuriranje, git commit po fazi.

---

## Pravila razvoja

- Pawn + AMXX 1.10 API; konvencije repoa (`csgo_` cvar prefiks, `CHAT_PREFIX`, `client_print_color`).
- Novi pluginovi u `plugins-csgo.ini`, config u `configs/`, novi audio/vizuelni asseti + FastDL.
- **Perf-first**: nikakve blokirajuće petlje po frame-u; sve teško raspoređeno po tikovima;
- Bezcurity: plugin mora proći A2/A3 merenje — ako pogorša tick profile, ne ulazi.
- Rad autonomno už dozvoljen za ceo ciklus (edit→compile→run→test→commit).

## Preporučeni redosled rada
**0 (gotovo) → A (hitreg) → B (sprej) → 1 → 3 → 2 → 4 → 5 → 6**
Prvo osiguramo da je osnova (feel) bolja od lan servera, pa ukrasimo.