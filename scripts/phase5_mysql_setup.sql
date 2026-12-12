-- Phase 5: MySQL User & Security Setup
-- Run as root in MySQL: mysql -u root -p < phase5_mysql_setup.sql

-- 1. Create dedicated csgo user (replace JAKA_LOZINKA with strong password)
CREATE USER 'csgo'@'localhost' IDENTIFIED BY 'JAKA_LOZINKA';
CREATE USER 'csgo'@'127.0.0.1' IDENTIFIED BY 'JAKA_LOZINKA';

-- 2. Grant privileges on csgo_mod database only
GRANT ALL PRIVILEGES ON `csgo_mod`.* TO 'csgo'@'localhost';
GRANT ALL PRIVILEGES ON `csgo_mod`.* TO 'csgo'@'127.0.0.1';

-- 3. Change root password (replace DRUGA_LOZINKA with strong password)
ALTER USER 'root'@'localhost' IDENTIFIED BY 'DRUGA_LOZINKA';
ALTER USER 'root'@'127.0.0.1' IDENTIFIED BY 'DRUGA_LOZINKA';

-- 4. Remove anonymous users, test database, remote root
DELETE FROM mysql.user WHERE User='';
DROP DATABASE IF EXISTS test;
DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';
DELETE FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost', '127.0.0.1', '::1');

FLUSH PRIVILEGES;

-- Verify
SELECT User, Host FROM mysql.user;
SHOW GRANTS FOR 'csgo'@'localhost';