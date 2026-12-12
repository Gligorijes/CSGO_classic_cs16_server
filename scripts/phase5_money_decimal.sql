-- Phase 5: Money column as DECIMAL(12,2)
-- Run on COPY of database first, then production after verification
-- mysql -u csgo -p csgo_mod < phase5_money_decimal.sql

USE csgo_mod;

-- 1. Check current data range
SELECT MIN(money), MAX(money) FROM csgo_data;

-- 2. Alter column (DECIMAL(12,2) = max 99,999,999.99 EUR)
ALTER TABLE csgo_data MODIFY money DECIMAL(12,2) NOT NULL DEFAULT 0.00;

-- 3. Verify
DESCRIBE csgo_data;
SELECT money FROM csgo_data LIMIT 5;

-- 4. Update csgo_core.sma CREATE TABLE statement:
-- Change: money FLOAT NOT NULL DEFAULT 0
-- To:     money DECIMAL(12,2) NOT NULL DEFAULT 0.00

-- In csgo_core.sma, find line with:
-- CREATE TABLE IF NOT EXISTS `csgo_data` (... money FLOAT NOT NULL DEFAULT 0 ...)
-- Replace with:
-- CREATE TABLE IF NOT EXISTS `csgo_data` (... money DECIMAL(12,2) NOT NULL DEFAULT 0.00 ...)