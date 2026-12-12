-- Phase 5: money column as DECIMAL(12,2)
-- Run on a COPY of the database first, then production after verification.
--   mysql -u root -p csgo_mod < scripts/phase5_money_decimal.sql
--
-- csgo_core.sma already creates new tables with DECIMAL(12,2); this script is
-- only for databases created by an older core (money FLOAT).

USE csgo_mod;

-- 1. Check current data range and non-finite values
SELECT MIN(money), MAX(money), COUNT(*) FROM csgo_data;

-- 2. Alter column (DECIMAL(12,2) = max 99,999,999.99 EUR)
ALTER TABLE csgo_data MODIFY money DECIMAL(12,2) NOT NULL DEFAULT 0.00;

-- 3. Verify
DESCRIBE csgo_data;
SELECT money FROM csgo_data LIMIT 5;
