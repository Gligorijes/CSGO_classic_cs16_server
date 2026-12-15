# CS:GO Mod Code Review — Brutal Honest Assessment

> **Napomena (2026-12-15):** Ovaj review je pisan 12.12.2026. Deo nalaza je u
> međuvremenu rešen u Phase 6 (atomski trade, shared DB sloj, session guardovi,
> market refund, SQL retry) i u dopuni od 15.12. (set_skin NONE guard, official
> skin katalog, team knives session-only native, heapsize fix). Preostali
> nalazi važe kao tehnički dug; aktuelno stanje je u `README.md` i
> `docs/PHASE6_STABILIZACIJA.md` §11.

## Executive Summary

**Verdict: The codebase works but is a maintenance nightmare.** ~6,000+ lines across 4 monolithic plugins with duplicated logic, zero separation of concerns, and several active bugs waiting to corrupt player data.

---

## 1. Critical Runtime Bugs (Fix Before Any Refactor)

### 1.1 SQL Error in `csgo_cases` (Active Data Corruption)
- **File:** `csgo_cases.sma` — duplicate skin parsing logic (lines 104-154) that **differs from core**
- Core parses `[Weapon - Skin]` sections; cases ignores them → skin IDs desync between plugins
- `find_skin_id` in trade uses different parsing than core's `csgo_find_skin` native
- **Result:** Trade verification reads wrong skin IDs → false "skin not owned" aborts OR wrong skin given

### 1.2 `csgo_mode` Load Failure
- **Log evidence:** "Failed to load csgo_mode" — likely missing model precache or cvar dependency
- Plugin loads after core but expects core's cvars to exist — race condition in `plugins.ini` order

### 1.3 Invalid Menu Handles
- Multiple menus created without `menu_destroy` on early exits (disconnect, MENU_EXIT)
- Leaks menu handles → eventually "Invalid menu handle" crashes

### 1.4 `weapon_molotov` Creation Failure
- `csgo_molotov.sma` tries to create entity but model precache missing or Ham hook registration order wrong

### 1.5 StatTrak Duplicate/Losing Skins
- Core has `csgo_stattrak_skins` table; cases/trade have separate logic
- No atomic transaction when marking ST — if SQL fails mid-way, skin becomes ST in memory but not DB (or vice versa)

---

## 2. Architectural Sins

### 2.1 **Copy-Paste Skin Parsing** (3x duplicated)
| Plugin | Lines | Bug Risk |
|--------|-------|----------|
| `csgo_core.sma` | 250-375 | Source of truth |
| `csgo_cases.sma` | 104-154 | Ignores `[Weapon]` sections → different order |
| `csgo_trade.sma` | 114-188 | Different quote parsing, no `SKINS_PATH` support |

**Every plugin maintains its own skin array.** Memory waste + desync guaranteed.

### 2.2 **11 Separate DB Connections** (Before `csgo_db` layer)
- Each plugin: `SQL_MakeDbTuple` + `SQL_Connect` → 11 tuples, 11 connections
- `csgo_db.sma` fixes this but **half the plugins still read cvars directly** instead of using `csgo_db_sql()`/`csgo_db_connection()`

### 2.3 **Global State Soup**
```pawn
// csgo_core.sma lines 112-117 — 40+ globals in one block
new playerData[MAX_PLAYERS + 1][playerInfo], Array:playerSkins[MAX_PLAYERS + 1], 
    Float:randomSkinPrice[WEAPON_ALL + 1], overallSkinChance[WEAPON_ALL + 1],
    bool:canPickup[MAX_PLAYERS + 1], Array:skins, Array:weapons, Array:market, 
    Handle:sql, Handle:connection, saveType, marketSkins, multipleSkins, defaultSkins,
    skinChance, skinChanceSVIP, silencerAttached, Float:skinChancePerMember, maxMarketSkins,
    Float:marketCommision, Float:killReward, Float:killHSReward, Float:bombReward,
    Float:defuseReward, Float:hostageReward, Float:winReward, Float:botMultiplier,
    Float:vipMultiplier, Float:svipMultiplier, minPlayers, minPlayerFilter,
    bool:end, bool:sqlConnected, sqlHost[64], sqlUser[64], sqlPassword[64], sqlDatabase[64],
    skinsPath[64], force, resetHandle, weaponHud,
    stTrakChance, Array:stattrakSkins[MAX_PLAYERS + 1], bool:stTrakLoaded[MAX_PLAYERS + 1], stattrakKills[MAX_PLAYERS + 1];
```
- No encapsulation, no module boundaries
- `csgo_clans` reads `csgo_core` globals via natives but also duplicates clan money logic
- `csgo_trade` re-loads `csgo_skins.ini` **again** into its own `skinMapName[]` array

### 2.4 **Menus = Spaghetti Code**
- `csgo_core.sma`: 700+ lines of menu handlers (`skins_menu`, `choose_weapon_menu`, `set_weapon_skin`, `buy_weapon_skin`, `random_weapon_skin`, `add_weapon_skin`, `exchange_skin_menu`, `give_skin_menu`, `market_menu`...)
- `csgo_clans.sma`: 1000+ lines of menus (`show_clan_menu`, `leader_menu`, `members_menu`, `applications_menu`, `bank_menu`, `wars_menu`, `invite_menu`, `disband_menu`...)
- **Zero separation** between UI and business logic
- SQL callbacks directly create/display menus → impossible to unit test

### 2.5 **Trade = Atomic in Name Only**
- `execute_trade()` (lines 998-1378) claims atomicity but:
  1. Verifies via SQL SELECT (async)
  2. Removes skins via `csgo_remove_skin` (async native → core SQL)
  3. Gives skins via `csgo_give_skin` (async native → core SQL)
  4. Moves money via `csgo_add_money` (async native → core SQL)
- **No transaction, no rollback if step 3 fails after step 2 succeeded**
- Rollback code exists but calls the **same async natives** — if DB is slow, rollback races with original operations

### 2.6 **Magic Numbers Everywhere**
```pawn
#define TASK_SKINS    1045
#define TASK_DATA     2592
#define TASK_AIM      3309
#define TASK_AD       4234
#define TASK_SHELL    5892
// ... 10 more task IDs scattered across 4 plugins
```
- No central task registry → collisions inevitable
- `csgo_ranks` uses `TASK_HUD = 7501`, `csgo_core` uses `TASK_DEPLOY = 7321` — close but not conflicting (yet)

### 2.7 **Inconsistent Save Types**
- `SAVE_NAME` (0) vs `SAVE_STEAM_ID` (1) — handled differently in **every plugin**
- `csgo_ranks` uses `name, steamid` composite PK; `csgo_clans` uses separate tables
- Migration path unclear — `csgo_reset_data` drops tables but doesn't migrate

---

## 3. Code Quality Issues

### 3.1 **No Error Handling Standards**
```pawn
// Pattern A: Log and continue
if (!SQL_Execute(query)) {
    SQL_QueryError(query, error, charsmax(error));
    log_to_file("csgo-error.log", "[CS:GO] Error: %s", error);
}

// Pattern B: Set failState
if (error) set_fail_state("[CS:GO] Failed!");

// Pattern C: Silent ignore
public ignore_handle(failState, Handle:query, error[], errorCode, data[], dataSize) { }

// Pattern D: Retry with task
set_task(1.0, "load_data", id);
```

### 3.2 **SQL Injection Vectors**
- `mysql_escape_string` used but **not consistently**
- `formatex(queryData, ..., "... WHERE name = ^"%s^"", playerData[id][SAFE_NAME])` — `SAFE_NAME` escaped at login but what if name changes?
- Dynamic table/column names never escaped (not parameterizable but still risky)

### 3.3 **Blocking Operations in Game Thread**
- `SQL_PrepareQuery` + `SQL_Execute` in `plugin_cfg` (synchronous!)
- `plugin_cfg` runs during map change — blocks server for seconds if DB slow
- `csgo_ranks.save_data` has **synchronous fallback** (lines 547-569) that opens new connection — **kills performance on map end**

### 3.4 **Memory Leaks**
- `ArrayCreate` in `plugin_precache` / `plugin_init` — `ArrayDestroy` only in `plugin_end`
- If plugin paused/unpaused, arrays recreated without destroy
- `playerSkins[MAX_PLAYERS + 1]` arrays never cleared on disconnect (only `ArrayClear` in `client_putinserver`)

### 3.5 **Race Conditions**
```pawn
// csgo_core.sma line 566-582: refund_player_listings
refund_player_listings(id)
{
    new marketSkin[marketInfo], name[64], steam[35];
    for (new i = ArraySize(market) - 1; i >= 0; i--)
    {
        ArrayGetArray(market, i, marketSkin);
        if (marketSkin[MARKET_OWNER] != id) continue;
        copy(name, charsmax(name), marketSkin[MARKET_OWNER_NAME]);
        copy(steam, charsmax(steam), marketSkin[MARKET_OWNER_STEAM]);
        refund_skin_to_db(name, steam, marketSkin[MARKET_WEAPON], marketSkin[MARKET_SKIN_NAME]);
        ArrayDeleteItem(market, i);
    }
}
```
- Called from `client_disconnected` — but `market` array shared globally
- Another player's disconnect concurrent iteration → index shift → wrong listing refunded

### 3.6 **Dead Code & Comments**
- `DISABLE_SUBMODELS` compile flag creates `#if defined` spaghetti (50+ blocks)
- `csgo_cases` has `nVault` queue code commented out but still compiled
- `csgo_trade` has `MAX_SKIN_MAP 2048` hard limit — arbitrary

---

## 4. Plugin-Specific Critique

### 4.1 `csgo_core.sma` (1,477 lines) — **God Object**
**Responsibilities:** Skin catalog, inventory, market, economy, menus, weapon models, StatTrak, native API, SQL schema
**Split Target:** 8 `.inl` files per proposal

### 4.2 `csgo_clans.sma` (1,678 lines) — **Menu Monolith**
**Responsibilities:** Clan CRUD, membership, applications, bank, wars, HUD, chat prefix
**Worst Offender:** `leader_menu_handle` (lines 532-596) — 7 sub-menus, each with own SQL callbacks
**Split Target:** 7 `.inl` files per proposal

### 4.3 `csgo_ranks.sma` (1,547 lines) — **Time Library Inside Game Plugin**
**Responsibilities:** ELO, rank display, HUD, top15s, medals, stats, **full UNIX/timezone library (lines 70-180)**
**Time utils:** 110 lines of leap-year, timezone, date parsing — belongs in `time_utils.inl`
**Split Target:** 6 `.inl` files per proposal

### 4.4 `csgo_trade.sma` (1,448 lines) — **Broken Atomicity**
**Responsibilities:** Session mgmt, inventory loading, menus, verification, execution, rollback
**Critical Bug:** `apply_trade` calls `csgo_remove_skin`/`csgo_give_skin` sequentially — **no DB transaction**
**Split Target:** 6 `.inl` files per proposal

---

## 5. Positive Patterns (Keep These)

1. **`csgo_db` layer** — single shared tuple/connection, lazy init, retry logic ✓
2. **`csgo_data.inc`** — shared SQL utilities (`cd_save_type`, `cd_where`, `cd_sql_init`) ✓
3. **Native API stability** — `csgomod.inc` well-documented, natives unchanged ✓
4. **`#pragma dynamic 65536` + `#pragma semicolon 1`** — good defaults ✓
5. **Multilingual support** via `%L` and dictionary files ✓
6. **Task-based async loading** — `client_putinserver` → `set_task(0.1, "load_data")` ✓

---

## 6. Refactor Priority Order (Per Proposal)

| Phase | Plugin | Risk | Reason |
|-------|--------|------|--------|
| 0 | **Fix runtime bugs** | Critical | SQL desync, menu leaks, molotov |
| 1 | `csgo_ranks` | Low | Least dependencies, isolated |
| 2 | `csgo_clans` | Medium | Uses core natives, self-contained |
| 3 | `csgo_trade` | High | Economy-critical, needs rollback fix first |
| 4 | `csgo_core` | Highest | Everything depends on it |
| 5+ | `csgo_vip_svip`, `csgo_accounts`, `csgo_craft`, `csgo_inventory` | Later | Lower priority |

---

## 7. Implementation Rules (Non-Negotiable)

1. **One plugin at a time** — compile, test, verify `amxx plugins` before next
2. **Move code only** — no renaming, no optimization, no SQL changes in same commit
3. **Public API frozen** — natives, forwards, cvars, commands, SQL schema unchanged
4. **State in `state.inl` only** — no duplicate globals across `.inl` files
5. **`plugin_init`/`plugin_cfg`/`plugin_natives`/`plugin_end` stay in `.sma`** — single definition
6. **Task IDs centralized** — `state.inl` or `tasks.inl`
7. **No new `.amxx` files** — `.inl` are included at compile time only
8. **Test after each `.inl` extraction** — not after whole plugin

---

## 8. Immediate Action Items

### Before Split (Phase 0):
- [ ] Fix `csgo_cases` skin parsing to match core (use `csgo_find_skin` native)
- [ ] Fix `csgo_mode` load order / missing precache
- [ ] Add `menu_destroy` on all early returns
- [ ] Fix `weapon_molotov` model precache
- [ ] Add StatTrak atomic marking (single SQL statement or transaction)
- [ ] Centralize task IDs in `include/csgo_tasks.inc`

### During Split:
- [ ] Create `scripting/modules/{core,clans,ranks,trade}/` directories
- [ ] Extract `state.inl` first for each plugin
- [ ] Extract one `.inl` at a time, test compile
- [ ] Verify native implementations stay in correct `.inl`

---

*Review completed. Ready to implement Phase 1 (`csgo_ranks`) split.*