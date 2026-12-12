@echo off
REM ============================================
REM Phase 5: Server & Network Deployment
REM Run as Administrator on the server machine
REM ============================================

echo [1/6] MySQL Setup
echo Run this in MySQL as root (edit placeholders first):
echo   mysql -u root -p ^< scripts\phase5_mysql_setup.sql
pause

echo [2/6] MySQL bind-address
echo Edit C:\xampp\mysql\bin\my.ini, add under [mysqld]:
echo   bind-address=127.0.0.1
echo Then restart MySQL:
echo   net stop mysql ^&^& net start mysql
pause

echo [3/6] Apache FastDL Config
echo Edit C:\xampp\apache\conf\httpd.conf per scripts\phase5_httpd.conf.patch
echo (Options -Indexes + asset allowlist; addons/configs/logs denied)
echo Then restart Apache:
echo   net stop apache2.4 ^&^& net start apache2.4
pause

echo [4/6] External Verification
echo Run from a machine on a DIFFERENT network (e.g. laptop on mobile data):
echo   powershell -ExecutionPolicy Bypass -File scripts\phase5_external_check.ps1
pause

echo [5/6] Daily Backup Task Scheduler
echo 1) Create C:\xampp\mysql\csgo_backup.cnf with [client] user/password/host
echo    (never commit it; restrict ACL to SYSTEM/Administrators)
echo 2) As Administrator:
echo   schtasks /create /tn "CSGO_Mysql_Backup" /tr "C:\full\path\scripts\phase5_backup.bat" /sc DAILY /st 03:00 /ru SYSTEM
pause

echo [6/6] One-time DB migrations (run on a COPY first!)
echo   mysql -u root -p csgo_mod ^< scripts\phase5_money_decimal.sql
echo   mysql -u root -p csgo_mod ^< scripts\phase5_skins_pk.sql
echo Runtime csgo_core.sma already creates money DECIMAL(12,2) and PK
echo (steamid, weapon, skin), so only existing databases need these scripts.
pause

echo All Phase 5 steps documented. Check scripts\ folder for SQL/PS1 files.
pause
