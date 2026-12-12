# HUD Channel Agreement (Dogovor o HUD kanalima)

## Pregled HUD poruka po pluginima

| Plugin | HUD Kanal | Sadržaj | Prioritet |
|--------|-----------|---------|-----------|
| **csgo_hud** | `-1.0, 0.15` (top-left) | Killfeed sa streacima, HS oznaka, T/CT skor | Visok |
| **csgo_hud** | `-1.0, 0.35` (top-right) | Damage indikator sa pravcem (strelica) | Visok |
| **csgo_ranks** | `-1.0, 0.02` (top-center) | Rank HUD: rang, ELO, novac, operacija, skin, StatTrak | Visok |
| **csgo_match** | `-1.0, 0.25` | Warmup countdown / Match point najava | Srednji |
| **csgo_roundinfo** | `-1.0, 0.55` | MVP najava (kraj runde) | Srednji |
| **csgo_roundinfo** | `-1.0, 0.65` | Damage report (kraj runde) | Srednji |
| **csgo_daily** | `-1.0, 0.35` | Daily reward claimed HUD | Nizak |
| **csgo_qol** | Nema | Samo chat poruke za AFK/ping | - |
| **csgo_spray** | `-1.0, 0.45` | Spray pattern vizualizacija (trainer mod) | Nizak |

## Pravila

1. **Killfeed** (`csgo_hud`) - uvek gore levo, ne sme da se preklapa
2. **Rank HUD** (`csgo_ranks`) - top-center, prihvaća sve korisnike, može biti dugačak
3. **Damage indikator** (`csgo_hud`) - gore desno, kratkotrajni
4. **Warmup/Match point** (`csgo_match`) - ispod killfeed-a, centrirano
4. **MVP/Damage report** (`csgo_roundinfo`) - ispod ostalog, prikazuje se samo na kraju runde
5. **Spray trainer** (`csgo_spray`) - samo u trainer modu, ispod damage indikatora

## Konflikti rešenja

- `csgo_hud` killfeed i `csgo_ranks` HUD - razliciti pozicije (levo vs centar)
- `csgo_match` warmup i `csgo_hud` killfeed - warmup je veci i centriran, killfeed ostaje levo
- `csgo_roundinfo` MVP i `csgo_hud` killfeed - MVP se prikazuje posle runde, killfeed se brise

## Testiranje

1. Uđi na server, pratiti HUD pozicije
2. Proveri da li se poruke preklapaju
3. Ako da - prilagoditi Y koordinate u respektivnim pluginima