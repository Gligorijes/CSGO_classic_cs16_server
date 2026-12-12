@echo off
REM ============================================================================
REM  phase5_backup.bat - dnevni MySQL backup za csgo_mod (Task Scheduler)
REM
REM  Lozinka se NE nalazi u repozitorijumu. Napravi jednom:
REM    C:\xampp\mysql\csgo_backup.cnf  (ACL: samo SYSTEM/Administrators citaju)
REM
REM    [client]
REM    user=csgo
REM    password=TVOJA_LOZINKA
REM    host=127.0.0.1
REM
REM  Zatim (kao Administrator):
REM    schtasks /create /tn "CSGO_Mysql_Backup" ^
REM      /tr "C:\cs16_server\scripts\phase5_backup.bat" ^
REM      /sc DAILY /st 03:00 /ru SYSTEM
REM ============================================================================

setlocal

set MYSQL_PATH=C:\xampp\mysql\bin\mysqldump.exe
set MYSQL_CNF=C:\xampp\mysql\csgo_backup.cnf
set DB_NAME=csgo_mod
set BACKUP_DIR=D:\backup
set KEEP_DAYS=14

if not exist "%MYSQL_PATH%" (
    echo [BACKUP] GRESKA: mysqldump nije nadjen: %MYSQL_PATH%
    exit /b 1
)

if not exist "%MYSQL_CNF%" (
    echo [BACKUP] GRESKA: nedostaje %MYSQL_CNF%
    echo [BACKUP] Napravi ga sa [client] user/password/host (vidi header skripte).
    exit /b 1
)

if not exist "%BACKUP_DIR%" mkdir "%BACKUP_DIR%"

REM Locale-independent timestamp (DATE ~-10 parsing fails with "Sat 12/12/2026")
for /f %%I in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set STAMP=%%I

if not defined STAMP (
    echo [%DATE% %TIME%] BACKUP FAILED: could not create timestamp >> "%BACKUP_DIR%\backup.log"
    exit /b 1
)

set OUT_FILE=%BACKUP_DIR%\csgo_mod_%STAMP%.sql
set TMP_FILE=%OUT_FILE%.tmp

"%MYSQL_PATH%" --defaults-extra-file="%MYSQL_CNF%" --single-transaction --quick --routines --events --default-character-set=utf8mb4 %DB_NAME% > "%TMP_FILE%"

if errorlevel 1 (
    if exist "%TMP_FILE%" del /q "%TMP_FILE%"
    echo [%DATE% %TIME%] BACKUP FAILED >> "%BACKUP_DIR%\backup.log"
    exit /b 1
)

move /y "%TMP_FILE%" "%OUT_FILE%" >nul

echo [%DATE% %TIME%] Backup OK: %OUT_FILE% >> "%BACKUP_DIR%\backup.log"

REM Keep only the last KEEP_DAYS days
forfiles /p "%BACKUP_DIR%" /m csgo_mod_*.sql /d -%KEEP_DAYS% /c "cmd /c del @path" 2>nul

echo [%DATE% %TIME%] Cleanup done >> "%BACKUP_DIR%\backup.log"
exit /b 0
