@echo off
REM Phase 5: Daily MySQL Backup via Windows Task Scheduler
REM Run: schtasks /create /tn "CSGO_Mysql_Backup" /tr "C:\path\phase5_backup.bat" /sc DAILY /st 03:00 /ru SYSTEM

set MYSQL_PATH=C:\xampp\mysql\bin\mysqldump.exe
set DB_USER=csgo
set DB_PASS=JAKA_LOZINKA
set DB_NAME=csgo_mod
set BACKUP_DIR=D:\backup
set DATE_FMT=%DATE:~-4,4%%DATE:~-7,2%%DATE:~-10,2%

if not exist "%BACKUP_DIR%" mkdir "%BACKUP_DIR%"

"%MYSQL_PATH%" -u %DB_USER% -p%DB_PASS% %DB_NAME% > "%BACKUP_DIR%\csgo_mod_%DATE_FMT%.sql"

if %errorlevel% neq 0 (
    echo [%DATE% %TIME%] BACKUP FAILED >> "%BACKUP_DIR%\backup.log"
    exit /b 1
)

echo [%DATE% %TIME%] Backup OK: csgo_mod_%DATE_FMT%.sql >> "%BACKUP_DIR%\backup.log"

REM Keep only last 7 days
forfiles /p "%BACKUP_DIR%" /m csgo_mod_*.sql /d -7 /c "cmd /c del @path"

echo [%DATE% %TIME%] Cleanup done >> "%BACKUP_DIR%\backup.log"
exit /b 0