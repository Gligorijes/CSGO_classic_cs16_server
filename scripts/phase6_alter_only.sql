-- Phase 6: ALTER-only migration (no DROP, no RENAME).
-- ---------------------------------------------------------------------------
-- Use this variant when the MySQL service account only has
-- SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX (no DROP).
--
-- It brings an old live schema to the shape the plugins expect:
--   * csgo_data.money -> DECIMAL(12,2)
--   * per-player tables keyed by steamid only
--   * csgo_skins / csgo_stattrak_skins keyed by (steamid, weapon, skin)
--
-- Preconditions:
--   * csgo_save_type must be 1 (SteamID)
--   * no duplicate steamid rows (see preflight below)
--   * full backup already exists
--
-- Usage:
--   mysql -u root csgo_mod < scripts/phase6_alter_only.sql
-- or, for a service user with ALTER rights:
--   mysql -u csgo -p csgo_mod < scripts/phase6_alter_only.sql

-- Preflight: these should return 0 rows. If they do not, stop and merge
-- the duplicates first; ADD PRIMARY KEY will fail otherwise.
SELECT 'data_dupes' AS check_name, steamid, COUNT(*) AS dup_rows
FROM csgo_data GROUP BY steamid HAVING COUNT(*) > 1;
SELECT 'accounts_dupes' AS check_name, steamid, COUNT(*) AS dup_rows
FROM csgo_accounts GROUP BY steamid HAVING COUNT(*) > 1;
SELECT 'daily_dupes' AS check_name, steamid, COUNT(*) AS dup_rows
FROM csgo_daily GROUP BY steamid HAVING COUNT(*) > 1;
SELECT 'hud_dupes' AS check_name, steamid, COUNT(*) AS dup_rows
FROM csgo_hud GROUP BY steamid HAVING COUNT(*) > 1;
SELECT 'levels_dupes' AS check_name, steamid, COUNT(*) AS dup_rows
FROM csgo_levels GROUP BY steamid HAVING COUNT(*) > 1;
SELECT 'ranks_dupes' AS check_name, steamid, COUNT(*) AS dup_rows
FROM csgo_ranks GROUP BY steamid HAVING COUNT(*) > 1;
SELECT 'scraps_dupes' AS check_name, steamid, COUNT(*) AS dup_rows
FROM csgo_scraps GROUP BY steamid HAVING COUNT(*) > 1;
SELECT 'clan_members_dupes' AS check_name, steamid, COUNT(*) AS dup_rows
FROM csgo_clans_members GROUP BY steamid HAVING COUNT(*) > 1;
SELECT 'skins_dupes' AS check_name, steamid, weapon, skin, COUNT(*) AS dup_rows
FROM csgo_skins GROUP BY steamid, weapon, skin HAVING COUNT(*) > 1;
SELECT 'stattrak_dupes' AS check_name, steamid, weapon, skin, COUNT(*) AS dup_rows
FROM csgo_stattrak_skins GROUP BY steamid, weapon, skin HAVING COUNT(*) > 1;

-- 1. Exact money
ALTER TABLE csgo_data MODIFY money DECIMAL(12,2) NOT NULL DEFAULT 0.00;

-- 2. One row per SteamID
ALTER TABLE csgo_data              DROP PRIMARY KEY, ADD PRIMARY KEY (steamid);
ALTER TABLE csgo_accounts          DROP PRIMARY KEY, ADD PRIMARY KEY (steamid);
ALTER TABLE csgo_daily             DROP PRIMARY KEY, ADD PRIMARY KEY (steamid);
ALTER TABLE csgo_hud               DROP PRIMARY KEY, ADD PRIMARY KEY (steamid);
ALTER TABLE csgo_levels            DROP PRIMARY KEY, ADD PRIMARY KEY (steamid);
ALTER TABLE csgo_ranks             DROP PRIMARY KEY, ADD PRIMARY KEY (steamid);
ALTER TABLE csgo_scraps            DROP PRIMARY KEY, ADD PRIMARY KEY (steamid);
ALTER TABLE csgo_clans_members     DROP PRIMARY KEY, ADD PRIMARY KEY (steamid);
ALTER TABLE csgo_clans_applications DROP PRIMARY KEY, ADD PRIMARY KEY (steamid, clan);

-- csgo_stattrak is created at runtime by csgo_stattrak.amxx (dynamic weapon
-- columns), so it may not exist yet. ALTER it only when present.
SET @stattrak_pk = (SELECT IF(COUNT(*) > 0,
    'ALTER TABLE csgo_stattrak DROP PRIMARY KEY, ADD PRIMARY KEY (steamid)',
    'DO 0')
    FROM information_schema.TABLES
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'csgo_stattrak');
PREPARE stattrak_stmt FROM @stattrak_pk;
EXECUTE stattrak_stmt;
DEALLOCATE PREPARE stattrak_stmt;

-- 3. One inventory row per (steamid, weapon, skin)
ALTER TABLE csgo_skins             DROP PRIMARY KEY, ADD PRIMARY KEY (steamid, weapon, skin);
ALTER TABLE csgo_stattrak_skins    DROP PRIMARY KEY, ADD PRIMARY KEY (steamid, weapon, skin);

-- 4. Accounts: hash format fits
ALTER TABLE csgo_accounts MODIFY pass VARCHAR(192);

-- 5. Verification
SELECT TABLE_NAME, GROUP_CONCAT(COLUMN_NAME ORDER BY SEQ_IN_INDEX) AS pk_columns
FROM information_schema.STATISTICS
WHERE TABLE_SCHEMA = DATABASE() AND INDEX_NAME = 'PRIMARY'
GROUP BY TABLE_NAME ORDER BY TABLE_NAME;

SELECT COLUMN_NAME, COLUMN_TYPE
FROM information_schema.COLUMNS
WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'csgo_data' AND COLUMN_NAME = 'money';

