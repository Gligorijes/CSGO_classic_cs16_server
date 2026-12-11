@echo off
REM ============================================================================
REM  db-backup.bat — dump csgo_mod baze u tools\backups\<DATUM>\
REM  Pokretati pre restarta servera / ručno. Zahteva mysqldump u PATH-u
REM  (XAMPP: C:\xampp\mysql\bin).
REM ============================================================================

setlocal

set DBUSER=root
set DBPASS=
set DBNAME=csgo_mod
set MYSQLBIN=C:\xampp\mysql\bin

set STAMP=%DATE:~6,4%-%DATE:~3,2%-%DATE:~0,2%_%TIME:~0,2%-%TIME:~3,2%
set STAMP=%STAMP: =0%
set OUTDIR=%~dp0backups\%STAMP%

if not exist "%~dp0backups" mkdir "%~dp0backups"
if not exist "%OUTDIR%" mkdir "%OUTDIR%"

echo [Backup] Dumping %DBNAME% -> %OUTDIR%\%DBNAME%.sql ...

"%MYSQLBIN%\mysqldump.exe" --user=%DBUSER% --password=%DBPASS% --host=127.0.0.1 --single-transaction --routines --events %DBNAME% > "%OUTDIR%\%DBNAME%.sql"

if errorlevel 1 (
    echo [Backup] GRESKA — proveri da li MySQL radi i da li je putanja do mysqldump ispravna.
    pause
    exit /b 1
)

echo [Backup] OK. Velicina:
for %%I in ("%OUTDIR%\%DBNAME%.sql") do echo %%~nI %%~zI bajtova

REM Cisti backup-e starije 14 dana
forfiles /p "%~dp0backups" /s /d -14 /c "cmd /c del @path" 2>nul

echo [Backup] Zavrseno.
pause