@echo off
setlocal enabledelayedexpansion
cd /d "%~dp0"

if not exist amxxpc.exe (
    echo [GRESKA] amxxpc.exe nije nadjen.
    echo Preuzmi AMXX 1.10 base paket ^(alliedmodders GitHub release, ta verzija kao server^)
    echo i kopiraj amxxpc.exe u ovaj folder.
    exit /b 1
)

if not exist "..\plugins" mkdir "..\plugins"
del compile.log 2>nul

set OK=0
set FAIL=0

for %%F in (*.sma) do (
    amxxpc.exe "%%F" -o"..\plugins\%%~nF.amxx" >> compile.log 2>&1
    if errorlevel 1 (
        echo [FAIL] %%~nF
        set /a FAIL+=1
    ) else (
        echo [ OK ] %%~nF
        set /a OK+=1
    )
)

echo.
echo Zavrseno: !OK! uspesno, !FAIL! neuspesno. Detalji: compile.log
if !FAIL! gtr 0 exit /b 1
exit /b 0