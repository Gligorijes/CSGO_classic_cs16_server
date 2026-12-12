@echo off
REM ============================================
REM Phase 5: Server & Network Deployment
REM Run as Administrator on the server machine
REM ============================================

echo [1/7] MySQL Setup
echo Run this in MySQL as root:
echo   mysql -u root -p < scripts\phase5_mysql_setup.sql
pause

echo [2/7] MySQL bind-address
echo Edit C:\xampp\mysql\bin\my.ini, add under [mysqld]:
echo   bind-address=127.0.0.1
echo Then restart MySQL:
echo   net stop mysql && net start mysql
pause

echo [3/7] Apache FastDL Config
echo Edit C:\xampp\apache\conf\httpd.conf per scripts\phase5_httpd.conf.patch
echo Then restart Apache:
echo   net stop apache2.4 && net start apache2.4
pause

echo [4/7] External Verification (run from PHONE on MOBILE DATA)
powershell -ExecutionPolicy Bypass -File scripts\phase5_external_check.ps1
pause

echo [5/7] Daily Backup Task Scheduler
echo Run as Administrator:
echo   schtasks /create /tn "CSGO_Mysql_Backup" /tr "C:\full\path\scripts\phase5_backup.bat" /sc DAILY /st 03:00 /ru SYSTEM
pause

echo [6/7] Money DECIMAL Migration (run on COPY first!)
echo   mysql -u csgo -p csgo_mod < scripts\phase5_money_decimal.sql
echo Update csgo_core.sma money column to DECIMAL(12,2), recompile
pause

echo [7/7] csgo_skins PK Migration (run on COPY first!)
echo   mysql -u csgo -p csgo_mod < scripts\phase5_skins_pk.sql
echo Verify no duplicates, test INSERT ON DUPLICATE KEY
pause

echo All Phase 5 steps documented. Check scripts\ folder for SQL/PS1 files.
pause