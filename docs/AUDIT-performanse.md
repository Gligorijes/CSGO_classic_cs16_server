# AUDIT — performanse i hitreg (FAZA A)

Datum: 2026-12-11 (azurirano posle A/B testova)
Metod: staticki audit svih `csgo_*.sma` + runtime merenje (`csgo_bench.amxx`)
scenariji: prazan server / 8v8 YaPB botovi / svi modovi aktivni vs pauzirani.

---

## 1. A/B eksperimenti (kljucni nalazi)

| Scenarij | avg jitter | max | napomena |
|---|---|---|---|
| 8v8 botovi, svi CS:GO modovi | 3.9 ms | 97 ms | 101 uzoraka, 2 spike-a |
| 8v8 botovi, **svi CS:GO pluginи pauzirani** | 4.4 ms | 98 ms | 88 uzoraka, 2 spike-a |
| **prazan server** (bez botova), modovi aktivni | 4.3 ms | 97 ms | 86 uzoraka, 2 spike-a |

**Zakljucak 1:** Tick profile je identican bez obzira na to da li su CS:GO
pluginи aktivni — nas plugin kod NIJE uzrok degradacije.

**Zakljucak 2:** I na praznom serveru postoje periodicni ~97ms stallovi
(~svakih 45-51s, uvek iste magnitude). To NIJE botovi, nije YaPB, nisu pluginи.
To je nivo: engine/Steam (steam_legacy base, VAC secure) ili **Windows
scheduler na radnoj masini** (mašina ima teske desktop procese + remote
Wi-Fi sesiju; hlds je standardno na Normal prioritetu).

## 2. Preduzeta resenja

| # | Resenje | Status |
|---|---|---|
| M1 | **HIGH prioritet procesa** u `start_local.bat` / `start_public.bat` (Windows scheduling) | ✅ RADI |
| M2 | `csgo_bench_autofill 8` — worst-case 8v8 scenario za sva merenja | ✅ RADI |
| F1 | `csgo_dm.sma`: kes spawn tacaka po mapi + fix invertovane logike najblizeg neprijatelja | ✅ |
| F2 | `csgo_ranks.sma`: `csgo_ranks_hud_refresh` cvar (default 0.5s, bila 0.1s = 320->64 HUD msg/s) | ✅ |
| F3 | `csgo_physics.sma`: prefilter za `FM_TraceLine` (float matematika po kesu, bez engine poziva kada nema shootable entiteta blizu) | ✅ |

## 3] Dalji plan (hitreg-first)

1. **Finalno merenje posle M1+M2+F1-F3** (u toku) — potvrda da nema regresije.
2. **Dedikovana masina**: kad podesis računar, ponoviti isti test — ocekivano
   da 97ms stallovi nestanu (bili su environment). Nas plugin vec ne dodaje
   nista na tick profile.
3. **Deferred (oprezno, uz merenje):** `csgo_core.sma` `update_client_data_post`
   radi pdata citanja svaki frame po klijentu (skin submodel sistem) — mozda
   keširanje poslednjeg weapon id; radi se samo ako merenje to zatrazi.
4. **Klijentska strana hitreg-a** (`ex_interp`, `cl_updaterate`, `rate`) —
   ne mozemo forsirati, al mozemo voditi (motd + autoexec vodic), vidi roadmap
   FAZA A5.
5. `amx_bench` + `logs/bench.log` je nas standardni alat za svaku buducu izmenu.

## 4] Pravila koja sledimo (da modovi ne ubiju feel)

- Nijedan plugin ne radi ozbiljnu petlju u per-frame forward-u (Think,
  UpdateClientData, TraceLine, EmitSound) bez early-out filtera.
- Sve "po rundi" tesko (spawn scanovi, teleportovi) kesira se po mapi ili
  rasporedjuje po tikovima (`set_task` + provere).
- HUD poruke: maksimalno 2-5 Hz po igracu.
- Svaka izmena prolazi merenje: `amx_bench_reset` → 8v8 2 min → `amx_bench`.
- MySQL/SQL se ne koristi u game-thread eventima (vec async u O'Zone kodu —
---

## Korekcija (2026-12-17): tick "spike" je bio AMXX task jitter, ne engine stall

Naknadno merenje stvarnog frame delta preko AMXX `engine` forward-a `server_frame()` (svaki engine frame, ne `set_task`) na punom serveru (65 pluginova + YaPB botovi, `csgo_mirage`) pokazalo je:
- `avg ~ 1.44-1.60 ms` (~625-695 FPS), `max ~ 3.8-5.2 ms` posle ucitavanja mape
- **0 frame spike-ova > 20 ms** kroz period u kome su stari `set_task(1.0)` probe (csgo_bench) prijavljivale ~90 ms devijacije
- jedini veliki frame delta je ocekivan map load (~0.8 s + 0.25 s)

Zakljucak: raniji `bench.log` ~90 ms spike je bio posledica AMXX repeating-task scheduler jitter-a (callback kasni ~90 ms iako engine frame-ovi teku glatko), a ne OS/Windows scheduler-a ni plugin koda. Hipoteza o "OS-level ~97 ms stallovima" je oborena; nema potrebe za dedikovanom masinom radi tick-a. `sys_ticrate 1000` ostaje.

## Dodatna hitreg optimizacija (2026-12-17)

- **ReHLDS unlag**: `sv_unlag 1`, `sv_maxunlag 0.5`, `sv_unlagpush 0.0`, `sv_unlagsamples 2` (prosek zadnja 2 paketa za stabilniji ping kod jittera), `sv_rehlds_movecmd_clamp_interp 1`; `sv_maxcmdrate/sv_mincmdrate` uklonjeni iz `server.cfg` jer nisu GoldSrc 1.6 cvari (bili su mrtve linije).
- **Klijentski net sync** (`csgo_hitreg.amxx`, novo): na join-u i svakom spawn-u salje `rate 100000`, `cl_updaterate 102`, `cl_cmdrate 101`, `ex_interp 0.01`, `cl_lc 1`, `cl_lw 1`; u userinfo-u forsira `cl_lc/cl_lw = 1` da unlag uvek bude aktivan. `say /hitreg` ispisuje server + klijentska podesavanja. Time je A5 (klijentski `ex_interp`/`rate`) resen automatski, ne samo vodicem.
- **TraceLine hot path**: `csgo_physics` sada pre svakog native poziva izlazi ako nema shootable entiteta u kesu, nije bullet trace (`conditions & 1`) ili `id` nije ziv igrac; `ShootableNear` poredi kvadrate distanci (bez `sqrt`). `csgo_cs2smoke_v2` `FM_TraceLine` ima `g_C_ActiveCount` (broj aktivnih dimova) i rane izlaze za `conditions`, `id` i `IN_ATTACK`, uz kesirane `get_gametime()`/`grow` van petlje; kada nema dima hook ne radi nijedan native poziv.
- **UpdateClientData**: `csgo_core` je uklonio dupli `get_pdata_int(OFFSET_ID)` po klijentu po snapshot-u (`weapon_entity()` vec cita isti offset).
- **Spray v3** (`csgo_spray.amxx`): CS:GO-like keyframe patterni za 15 oruzja (ukljucujuci SG 550 i G3SG1), 30 metaka, default easy skaliranje `csgo_spray_vertical_scale 0.85` / `csgo_spray_horizontal_scale 0.65`, reset `0.40 s`, cist prvi metak nove serije; ispravljena orijentacija vizualizacije (pitch negativno = gore, yaw pozitivno = desno). Detalji u `README.md` i `csgo_spray_patterns.ini`.
