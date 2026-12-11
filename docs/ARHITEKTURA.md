# ARHITEKTURA — kako je server sastavljen

## 1. Slojevi

```
hlds.exe (ReHLDS 3.15, steam_legacy base)
  ├── ReGameDLL (mp.dll)
  ├── Metamod-r
  │     ├── amxmodx_mm.dll  ──> AMX Mod X 1.10 (Pawn plugins)
  │     └── yapb.dll        ──> YaPB botovi (ZPB)
  └── cstrike/ (mod)
```

## 2. Plugin slojevi (plugins-csgo.ini redosled — BITNO!)

Redosled je **nameran**: `csgo_core.amxx` prvi jer registruje
`csgo_save_type` cvar koji svi ostali bind-uju. Core takođe drži:
`csgo_skins` (inventar), `csgo_data` (money), market, skin drop.

```
csgo_core        — money, skinovi, market, drop, ST sistem savi na ovo
csgo_clans/accounts/nades/vip/...  — O'Zone moduli
csgo_statake/ranks/assist_revenge  — statistika
=== NAŠE FAZE ===
csgo_bench/spray/sounds/hud/settings/match
csgo_daily/levels/cases/trade/craft/inventory
csgo_buymenu (re-enabled, bypass zatvoren)
```

**Pravilo**: novi plugin koji koristi `csgo_save_type` MORA biti posle
`csgo_core` u plugins-csgo.ini ILI da koristi sigurni fallback:
`new p = get_cvar_pointer("csgo_save_type"); bind_pcvar_num(p ? p : create_cvar("csgo_save_type", "0"), saveType);`

## 3. Baza (MySQL) — stanje

**11 pluginа otvara SVOJU konekciju** (`SQL_MakeDbTuple`). To je
poznati tehnički dug — raditi:
- zajednički `csgo_db` sloj ili barem jednu shared konekciju,
- trenutno je prihvatljivo jer su svi upiti async (`SQL_ThreadQuery`)
  i konekcije se grade jednokratno.

Tabele (sve se same kreiraju `CREATE TABLE IF NOT EXISTS`):

| Tabela | Plugin | Ključ |
|---|---|---|
| csgo_data | core | (name, steamid) |
| csgo_skins | core | (name, steamid, weapon, skin) |
| csgo_stattrak_skins | core | (name, steamid, weapon, skin) |
| csgo_ranks / csgo_hud | ranks | (name, steamid) |
| csgo_stattrak | statake | (name, steamid) |
| csgo_accounts | accounts | (name, steamid) |
| csgo_clans (+members/applications/wars) | clans | id / (name, steamid, ...) |
| csgo_case_inventory | cases | (name, steamid, case_type) |
| csgo_scraps | craft | (name, steamid) |
| csgo_levels | levels | (name, steamid) |
| csgo_daily | daily | (name, steamid) |

`csgo_operations` (misije) koristi **nVault fajl**, ne MySQL — jedina
nekonzistentnost.

**Backup**: `tools/db-backup.bat` (mysqldump, čisti >14 dana). Planiraj
preko Task Scheduler-a na dnevnom nivou.

## 4. Precache budget (512 limit) — IZMERENO

Engine ima **tvrd limit od 512 precached modela/spriteova po mapi**.
Mereno (Dec 2026):

| Stavka | Broj |
|---|---|
| Unikatnih skin modela iz `csgo_skins.ini` | **67** (1206 skinova, svi spakovani u bodygroup-e) |
| Crosshair spriteva | 16 |
| Smoke sprite (csgo_smoke/cs2smoke dele) | 1 |
| Stock CS modeli/spritevi | ~50-80 |
| **Ukupno** | **~120-150 od 512** |

**Slobodno: ~350 slotova.** Jednom je zabeležen `Host_Error ... 512 limit`
— uzrokovano verovatno mapom sa mnogo entiteta, ne skinovima. Pravila:
- Nikada ne dodavati novi model po skinu (uvek bodygroup)
- Nove sprite zvuke grupovati u jedan fajl gde je moguće

## 5. Ekonomija — faucet/sink (projekat)

| Izvor (ulazi) | Iznos | Sink (izлазi) | Iznos |
|---|---|---|---|
| Kill reward | ~0.2-0.3 EUR/kil | Case + key | 5.00 EUR |
| Daily | 1.00-2.75 EUR (streak) | Market provizija | 10% prodaje |
| Level reward | 2.00 EUR / neparan level | Craft (skin) | 8-640 scrapova |
| Case drop | vrednost skina | — | — |

**Pravilo**: svaki novi faucet (nagrada) mora imati odgovarajući sink
(cena kutije, craft, market) da ne dodje do inflacije. Scrap-e dobijene
rastavljanjem su sink za duplikate — dobar mehanizam.

## 6. Sigurnost / ops

- rcon password: `hlds/cstrike/secret.cfg` (gitignored) — menjati pre public launch
- FastDL (89.216.172.186) je HTTP — staviti Apache basic auth
- MySQL: root bez lozinke lokalno OK; za public — poseban user
- Svi SQL stringovi se escape-uju (`mysql_escape_string`)