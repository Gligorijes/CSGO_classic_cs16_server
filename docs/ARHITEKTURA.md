# Arhitektura CS:GO Moda

## Pravilo: Modul ne piše u tuđe tabele

Svaki modul poseduje sopstvene tabele i izlaže javne native. Ostali moduli **ne smuju** da rade `INSERT/UPDATE/DELETE` na tuđe tabele.

---

## Sistemi i vlasnici tabela

| Sistem | Tabele (vlasnik) | Javni natives (API) |
|--------|------------------|---------------------|
| **csgo_core** | `csgo_skins`, `csgo_stattrak_skins`, `csgo_data` | `csgo_get_money`, `csgo_add_money`, `csgo_set_money`, `csgo_get_skin`, `csgo_give_skin`, `csgo_remove_skin`, `csgo_equip_skin`, `csgo_find_skin`, `csgo_get_skin_count`, `csgo_get_skin_rarity`, `csgo_is_skin_stattrak`, `csgo_get_equipped_stattrak`, `csgo_can_reward`, `csgo_get_min_players`, `csgo_mark_skin_stattrak`, `csgo_get_owned_skin_count`, `csgo_apply_default_knife`, `csgo_get_user_vip`, `csgo_get_user_svip`, `csgo_get_user_clan`, `csgo_get_clan_members`, `csgo_get_user_zeus`, `csgo_get_user_molotov` |
| **csgo_levels** | `csgo_levels` | `csgo_get_case_tokens` |
| **csgo_ranks** | `csgo_ranks`, `csgo_ranks_medals` | (samo čita core novac/kornice) |
| **csgo_cases** | `csgo_case_inventory` | `csgo_give_case` (jedini izvor istine za kutije; nema nVault queue-a) |
| **csgo_daily** | `csgo_daily` | (samo koristi `csgo_add_money`, `csgo_give_case`) |
| **csgo_craft** | `csgo_scraps` | `csgo_get_scrap`, `csgo_add_scrap`, `csgo_set_scrap` |
| **csgo_inventory** | (samo čita `csgo_skins`) | (samo koristi `csgo_equip_skin`) |
| **csgo_trade** | `csgo_trade_sessions` | (samo koristi `csgo_give_skin`, `csgo_remove_skin`, `csgo_find_skin`, `csgo_get_skin_count`) |
| **csgo_dm** | (nema tabela) | — |
| **csgo_retakes** | (nema tabela) | — |
| **csgo_roundinfo** | (nema tabela) | — |
| **csgo_match** | (nema tabela) | — |
| **csgo_qol** | (nema tabela) | — |
| **csgo_hud** | (nema tabela) | — |
| **csgo_operations** | `csgo_operations` | — |
| **csgo_clans** | `csgo_clans`, `csgo_clans_members`, `csgo_clans_applications`, `csgo_clans_wars` | `csgo_get_user_clan`, `csgo_get_clan_members` |
| **csgo_accounts** | `csgo_accounts` | — |
| **csgo_vip_svip** | ( koristi core naloge ) | `csgo_get_user_vip`, `csgo_get_user_svip` |

---

## Native kapije (Gatekeepers)

| Native | Svrha | Pozivaju |
|--------|-------|----------|
| `csgo_can_reward(id)` | Blokira XP/novac/kutije u DM, Retakes, warmup, knife round, < min_players | `csgo_levels::add_xp`, `csgo_ranks::client_death/bomb/hostage`, `csgo_operations::add_progress`, `csgo_stattrak::client_death`, `csgo_cases::open_case`, `csgo_daily::claim` |
| `csgo_find_skin(weapon, name)` | Jedinstveni lookup skin indeksa | `csgo_craft`, `csgo_inventory`, `csgo_trade`, `csgo_cases` (za trade-up proveru) |
| `csgo_get_skin_count(id, skinId)` | Provera vlasništva pre uklanjanja | `csgo_craft::tradeup`, `csgo_craft::scrap`, `csgo_trade::apply_trade` |
| `csgo_equip_skin(id, skinId)` | Atomsko opremiti skin (briše ACTIVE, postavlja novi) | `csgo_inventory`, `csgo_trade` |

---

## Valuta (jedinstveni prikaz: EUR)

| Valuta | Tabela | Native za čitanje |
|--------|--------|-------------------|
| Novac (EUR) | `csgo_data.money` | `csgo_get_money` |
| Scrap | `csgo_scraps.scraps` | `csgo_get_scrap` |
| Case tokens | `csgo_levels.cases` | `csgo_get_case_tokens` |
| Kill/HS/BM/Defuse/Win/Hostage novac | `csgo_data.money` (core dodeljuje) | `csgo_get_money` |

---

## StatTrak (10% rare variant)

- **Ne postoji** "StatTrak na svakom oružju" (stari `csgo_stattrak.amxx` onemogućen)
- **Sistem**: 10% šansa pri dropu (case/craft/trade-up) da skin bude ST varijanta
- **Čuva se u**: `csgo_stattrak_skins` (kolona `kills INT NOT NULL DEFAULT 0`)
- **Broji**: Samo killove pravih igrača (botovi, TK, warmup, DM se ne broje)
- **HUD**: `csgo_get_equipped_stattrak` vraća kill count za trenutno equipovani ST skin

---

## HUD kanali (dogovor)

| Plugin | Pozicija | Sadržaj |
|--------|----------|---------|
| `csgo_hud` | Top-left (0.15) | Killfeed + streaks + HS |
| `csgo_hud` | Top-right (0.35) | Damage indicator + pravac |
| `csgo_ranks` | Top-center (0.02) | Rank, ELO, novac, StatTrak, operacija |
| `csgo_match` | Center (0.25) | Warmup / Match point |
| `csgo_roundinfo` | Below (0.55/0.65) | MVP + Damage report (kraj runde) |
| `csgo_spray` | Lower (0.45) | Spray pattern (trainer mod) |

---

## Pravila za developere

1. **Nikada ne piši u tuđe tabele** – koristi natives
2. **Sve nagrade idu kroz `csgo_can_reward`** – automatski blokira farm u DM/warmup
3. **Skin lookup samo preko `csgo_find_skin`** – ne praviti lokalne mape
4. **Vlasništvo proveri `csgo_get_skin_count` PRE `csgo_remove_skin`**
5. **Opremanje skinova samo preko `csgo_equip_skin`** – on radi DELETE ACTIVE + INSERT ACTIVE
6. **Valuta u chat/meniji uvek "EUR"** (konstanta `CURRENCY_SYMBOL`)
7. **Dodavanje novih tabela** – dodaj u `plugin_cfg` core-a sa `CREATE TABLE IF NOT EXISTS`
8. **Native registruju se u `plugin_natives` core-a** – ne u pojedinačnim pluginima