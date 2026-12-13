-- Phase 6 rollback
-- ---------------------------------------------------------------------------
-- Reverts schema changes made by scripts/phase6_stabilization.sql.
-- Only valid together with reverting the plugin binaries to the pre-phase6
-- build. The old code expects PK (name, steamid, ...) and FLOAT money.
--
-- WARNING: this DISCARDS every skin/ledger change made after the migration
-- (the pre-migration csgo_skins_old_phase6 snapshot is restored).
-- Take a fresh dump before running.
--
--   mysql -u root csgo_mod < scripts/phase6_rollback.sql
-- ---------------------------------------------------------------------------

-- 1. Restore csgo_skins from the migration snapshot.
DROP TABLE IF EXISTS csgo_skins_phase6;
RENAME TABLE csgo_skins TO csgo_skins_phase6,
             csgo_skins_old_phase6 TO csgo_skins;
DROP TABLE csgo_skins_phase6;

-- 2. Restore csgo_stattrak_skins from the migration snapshot.
DROP TABLE IF EXISTS csgo_stattrak_skins_phase6;
RENAME TABLE csgo_stattrak_skins TO csgo_stattrak_skins_phase6,
             csgo_stattrak_skins_old_phase6 TO csgo_stattrak_skins;
DROP TABLE csgo_stattrak_skins_phase6;

-- 3. Money back to FLOAT.
ALTER TABLE csgo_data MODIFY money FLOAT NOT NULL DEFAULT 0;

-- 4. Restore the name+steamid primary keys.
ALTER TABLE csgo_data               DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid);
ALTER TABLE csgo_daily              DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid);
ALTER TABLE csgo_hud                DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid);
ALTER TABLE csgo_levels             DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid);
ALTER TABLE csgo_ranks              DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid);
ALTER TABLE csgo_scraps             DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid);
ALTER TABLE csgo_clans_members      DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid);
ALTER TABLE csgo_clans_applications DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid, clan);

SET @stattrak_pk = (SELECT IF(COUNT(*) > 0,
    'ALTER TABLE csgo_stattrak DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid)',
    'DO 0')
    FROM information_schema.TABLES
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'csgo_stattrak');
PREPARE stattrak_stmt FROM @stattrak_pk;
EXECUTE stattrak_stmt;
DEALLOCATE PREPARE stattrak_stmt;

-- 5. csgo_accounts: restore the old composite key, but DO NOT shrink pass.
--    Shrinking VARCHAR(192) back to VARCHAR(32) would truncate any SHA-256
--    hash written after the migration.
ALTER TABLE csgo_accounts DROP PRIMARY KEY, ADD PRIMARY KEY (name, steamid);

-- 6. Tables introduced by phase 6.
DROP TABLE IF EXISTS csgo_case_inventory;
DROP TABLE IF EXISTS csgo_trade_ledger;

SELECT TABLE_NAME, GROUP_CONCAT(COLUMN_NAME ORDER BY ORDINAL_POSITION) AS pk_columns
FROM information_schema.KEY_COLUMN_USAGE
WHERE TABLE_SCHEMA = DATABASE() AND CONSTRAINT_NAME = 'PRIMARY'
GROUP BY TABLE_NAME ORDER BY TABLE_NAME;
