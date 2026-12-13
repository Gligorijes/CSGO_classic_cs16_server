-- Phase 6: stabilization schema migration
-- ---------------------------------------------------------------------------
-- Goal: make the live schema match what csgo_core/csgo_accounts/csgo_cases
-- expect, so SteamID-keyed saves cannot create duplicate rows after a rename
-- and money is exact (DECIMAL, not FLOAT).
--
-- RUN ON A COPY FIRST. This script has NO `USE` statement on purpose:
--   mysql -u root csgo_mod_staging < scripts/phase6_stabilization.sql
--
-- Preconditions:
--   * csgo_save_type must be 1 (SteamID). That is the shipped default.
--   * Take a full dump before running (mysqldump csgo_mod > backup.sql).
--
-- Rollback: scripts/phase6_rollback.sql (restores csgo_skins backup and old
-- PK shapes; the pass-column widening is intentionally NOT reverted because
-- shrinking it would truncate SHA-256 hashes).
-- ---------------------------------------------------------------------------

-- 0. Preflight: duplicates that would make an ALTER ... ADD PRIMARY KEY fail.
SELECT 'skins_dupes' AS check_name, steamid, weapon, skin, COUNT(*) AS rows_merged, SUM(count) AS copies_after
FROM csgo_skins GROUP BY steamid, weapon, skin HAVING COUNT(*) > 1;

SELECT 'money_range' AS check_name, MIN(money), MAX(money), COUNT(*) FROM csgo_data;

SELECT 'null_steamids' AS check_name, 'data' AS tbl, COUNT(*) FROM csgo_data WHERE steamid IS NULL OR steamid = ''
UNION ALL SELECT 'null_steamids', 'accounts', COUNT(*) FROM csgo_accounts WHERE steamid IS NULL OR steamid = ''
UNION ALL SELECT 'null_steamids', 'daily', COUNT(*) FROM csgo_daily WHERE steamid IS NULL OR steamid = ''
UNION ALL SELECT 'null_steamids', 'hud', COUNT(*) FROM csgo_hud WHERE steamid IS NULL OR steamid = ''
UNION ALL SELECT 'null_steamids', 'levels', COUNT(*) FROM csgo_levels WHERE steamid IS NULL OR steamid = ''
UNION ALL SELECT 'null_steamids', 'ranks', COUNT(*) FROM csgo_ranks WHERE steamid IS NULL OR steamid = ''
UNION ALL SELECT 'null_steamids', 'scraps', COUNT(*) FROM csgo_scraps WHERE steamid IS NULL OR steamid = ''
UNION ALL SELECT 'null_steamids', 'clans_members', COUNT(*) FROM csgo_clans_members WHERE steamid IS NULL OR steamid = ''
UNION ALL SELECT 'null_steamids', 'stattrak_skins', COUNT(*) FROM csgo_stattrak_skins WHERE steamid IS NULL OR steamid = '';

-- 1. csgo_skins: rebuild with PK(steamid, weapon, skin); copies are SUMMED
--    so no purchased copy is lost.
DROP TABLE IF EXISTS csgo_skins_new;
CREATE TABLE csgo_skins_new (
    name    VARCHAR(64),
    steamid VARCHAR(35) NOT NULL,
    weapon  VARCHAR(35) NOT NULL,
    skin    VARCHAR(64) NOT NULL,
    count   INT NOT NULL DEFAULT 1,
    PRIMARY KEY (steamid, weapon, skin)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

INSERT INTO csgo_skins_new (name, steamid, weapon, skin, count)
SELECT MAX(name), steamid, weapon, skin, SUM(count)
FROM csgo_skins
GROUP BY steamid, weapon, skin;

RENAME TABLE csgo_skins TO csgo_skins_old_phase6,
             csgo_skins_new TO csgo_skins;

SELECT SUM(count) AS copies_after_skins_migration FROM csgo_skins;

-- 2. csgo_stattrak_skins: PK(steamid, weapon, skin); StatTrak kills are SUMmed.
DROP TABLE IF EXISTS csgo_stattrak_skins_new;
CREATE TABLE csgo_stattrak_skins_new (
    name    VARCHAR(64),
    steamid VARCHAR(35) NOT NULL,
    weapon  VARCHAR(35) NOT NULL,
    skin    VARCHAR(64) NOT NULL,
    kills   INT NOT NULL DEFAULT 0,
    PRIMARY KEY (steamid, weapon, skin)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

INSERT INTO csgo_stattrak_skins_new (name, steamid, weapon, skin, kills)
SELECT MAX(name), steamid, weapon, skin, SUM(kills)
FROM csgo_stattrak_skins
GROUP BY steamid, weapon, skin;

RENAME TABLE csgo_stattrak_skins TO csgo_stattrak_skins_old_phase6,
             csgo_stattrak_skins_new TO csgo_stattrak_skins;

-- 3. Money as exact DECIMAL(12,2) (was FLOAT).
ALTER TABLE csgo_data MODIFY money DECIMAL(12,2) NOT NULL DEFAULT 0.00;

-- 4. Per-player tables keyed by SteamID only. ALTER fails (and aborts the
--    script) if duplicates exist, instead of silently dropping data.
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

-- 5. Accounts: widen pass for the salted SHA-256 format
--    ("sha256$<iterations>$<salt>$<64 hex>" ~= 110 chars).
ALTER TABLE csgo_accounts MODIFY pass VARCHAR(192);

-- 6. New tables owned by csgo_core / csgo_cases. IF NOT EXISTS so it is safe
--    if the plugins already created them at runtime.
CREATE TABLE IF NOT EXISTS `csgo_case_inventory` (
    `name` VARCHAR(64),
    `steamid` VARCHAR(35) NOT NULL,
    `case_type` INT NOT NULL DEFAULT 0,
    `cases` INT NOT NULL DEFAULT 0,
    `keys` INT NOT NULL DEFAULT 0,
    PRIMARY KEY (`steamid`, `case_type`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `csgo_trade_ledger` (
    `id` BIGINT NOT NULL AUTO_INCREMENT,
    `trade_key` VARCHAR(96) NOT NULL,
    `init_steam` VARCHAR(35) NOT NULL,
    `target_steam` VARCHAR(35) NOT NULL,
    `init_name` VARCHAR(64),
    `target_name` VARCHAR(64),
    `init_euro` DECIMAL(12,2) NOT NULL DEFAULT 0,
    `target_euro` DECIMAL(12,2) NOT NULL DEFAULT 0,
    `items` TEXT,
    `created` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `trade_key` (`trade_key`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 7. Verify.
SELECT TABLE_NAME, GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION) AS pk_columns
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'PRIMARY'
GROUP BY TABLE_NAME ORDER BY TABLE_NAME;

SELECT SUM(count) AS copies_after_migration FROM csgo_skins;
