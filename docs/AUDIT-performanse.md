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
