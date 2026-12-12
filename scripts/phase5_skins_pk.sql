-- Phase 5: csgo_skins Primary Key Fix
-- Run on COPY of database first, then production after verification
-- mysql -u csgo -p csgo_mod < phase5_skins_pk.sql

USE csgo_mod;

-- 1. Check for duplicates (should be 0 rows after fix)
SELECT steamid, weapon, skin, COUNT(*) as cnt
FROM csgo_skins
GROUP BY steamid, weapon, skin
HAVING COUNT(*) > 1;

-- 2. If duplicates exist, merge them (keep highest count, sum counts):
-- This is a sample - adjust as needed
/*
CREATE TEMPORARY TABLE skins_dedup AS
SELECT steamid, weapon, skin, MAX(count) as count, MAX(name) as name
FROM csgo_skins
GROUP BY steamid, weapon, skin;

TRUNCATE TABLE csgo_skins;
INSERT INTO csgo_skins SELECT * FROM skins_dedup;
DROP TEMPORARY TABLE skins_dedup;
*/

-- 3. Drop old PK and add new one (steamid, weapon, skin)
-- Note: csgo_save_type "1" = SteamID, so steamid is the unique identifier
ALTER TABLE csgo_skins DROP PRIMARY KEY;
ALTER TABLE csgo_skins ADD PRIMARY KEY (steamid, weapon, skin);

-- 4. Verify
SHOW INDEX FROM csgo_skins WHERE Key_name = 'PRIMARY';

-- 5. Update csgo_core.sma INSERT statements to use ON DUPLICATE KEY UPDATE:
-- Current: INSERT INTO csgo_skins (name, steamid, weapon, skin) VALUES (...) ON DUPLICATE KEY UPDATE count = count + 1
-- This already works with new PK since steamid is in PK

-- 6. Update csgo_inventory.sma and csgo_trade.sma queries:
-- They SELECT from csgo_skins - no changes needed (same columns)
-- But csgo_inventory uses (name, steamid) in WHERE - change to steamid WHERE possible