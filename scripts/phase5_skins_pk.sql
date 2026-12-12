-- Phase 5: csgo_skins primary-key migration
-- Run on a COPY of the database first, verify, then production.
--   mysql -u root -p csgo_mod < scripts/phase5_skins_pk.sql
--
-- Old PK was (name, steamid, weapon, skin); new PK is (steamid, weapon, skin)
-- so one player cannot own the same skin twice (matches csgo_core.sma).
-- Duplicate counts are SUMMED (not MAX) so no copies are lost.

USE csgo_mod;

-- 1. Inspect duplicates before migrating (informational)
SELECT steamid, weapon, skin, COUNT(*) AS rows_merged, SUM(count) AS copies_after
FROM csgo_skins
GROUP BY steamid, weapon, skin
HAVING COUNT(*) > 1;

-- 2. Build the new table explicitly (do not rely on LIKE: it copies old PK)
DROP TABLE IF EXISTS csgo_skins_new;
CREATE TABLE csgo_skins_new (
    name    VARCHAR(64),
    steamid VARCHAR(35) NOT NULL,
    weapon  VARCHAR(35) NOT NULL,
    skin    VARCHAR(64) NOT NULL,
    count   INT NOT NULL DEFAULT 1,
    PRIMARY KEY (steamid, weapon, skin)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 3. Merge rows by PK, summing copies. MAX(name) only picks a display name.
START TRANSACTION;

INSERT INTO csgo_skins_new (name, steamid, weapon, skin, count)
SELECT MAX(name), steamid, weapon, skin, SUM(count)
FROM csgo_skins
GROUP BY steamid, weapon, skin;

-- 4. Atomically swap tables (RENAME TABLE is atomic in MySQL/MariaDB)
RENAME TABLE csgo_skins TO csgo_skins_old,
             csgo_skins_new TO csgo_skins;

COMMIT;

-- 5. Verify: total copies must match the pre-migration SUM(count)
SELECT SUM(count) AS copies_after_migration FROM csgo_skins;
SHOW INDEX FROM csgo_skins WHERE Key_name = 'PRIMARY';

-- 6. After verification + a working server restart, remove the backup table:
-- DROP TABLE csgo_skins_old;
