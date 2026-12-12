-- Phase 5: MySQL user & security setup
-- Run as root in MySQL: mysql -u root -p < phase5_mysql_setup.sql
-- Replace placeholders before running. Safe to re-run (idempotent-ish: users
-- are dropped and recreated with the same password from this file).

-- 1. Database (utf8mb4 for player names)
CREATE DATABASE IF NOT EXISTS `csgo_mod`
    CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- 2. Dedicated user: drop + create so re-running does not fail.
DROP USER IF EXISTS 'csgo'@'localhost';
DROP USER IF EXISTS 'csgo'@'127.0.0.1';
CREATE USER 'csgo'@'localhost' IDENTIFIED BY 'JAKA_LOZINKA';
CREATE USER 'csgo'@'127.0.0.1' IDENTIFIED BY 'JAKA_LOZINKA';

-- 3. Least privilege: only DML + schema creation/alteration needed at boot
--    (plugins run CREATE TABLE IF NOT EXISTS and ADD COLUMN IF NOT EXISTS).
--    No DROP, no GRANT OPTION, no access to other databases.
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX
    ON `csgo_mod`.* TO 'csgo'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, INDEX
    ON `csgo_mod`.* TO 'csgo'@'127.0.0.1';

-- 4. Change root password (replace DRUGA_LOZINKA with a strong password)
ALTER USER 'root'@'localhost' IDENTIFIED BY 'DRUGA_LOZINKA';
CREATE USER IF NOT EXISTS 'root'@'127.0.0.1' IDENTIFIED BY 'DRUGA_LOZINKA';
ALTER USER 'root'@'127.0.0.1' IDENTIFIED BY 'DRUGA_LOZINKA';

-- 5. Remove anonymous users, test database, remote root
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');

FLUSH PRIVILEGES;

-- Verify
SELECT User, Host FROM mysql.user;
SHOW GRANTS FOR 'csgo'@'localhost';
