@echo off
setlocal
cd /d "%~dp0"
title CS 1.6 ReHLDS (PUBLIC)

echo Checking MySQL (XAMPP)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='SilentlyContinue'; if(-not (Get-Process mysqld)){ Write-Host 'Starting MySQL...'; Start-Process 'C:\xampp\mysql_start.bat' -WorkingDirectory 'C:\xampp' -WindowStyle Hidden }; $ok=$false; for($i=0;$i -lt 30;$i++){ $c=New-Object Net.Sockets.TcpClient; try{ $c.Connect('127.0.0.1',3306); $c.Close(); $ok=$true; break }catch{ Start-Sleep -Seconds 1 } }; if($ok){ Write-Host 'MySQL ready (127.0.0.1:3306).' } else { Write-Host 'WARNING: MySQL NOT ready on 127.0.0.1:3306 after 30s! CS:GO Mod ce raditi bez baze.' }"

echo Checking Apache (FastDL)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='SilentlyContinue'; if(-not (Get-Process httpd)){ Write-Host 'Starting Apache...'; Start-Process 'C:\xampp\apache_start.bat' -WorkingDirectory 'C:\xampp' -WindowStyle Hidden }; $ok=$false; for($i=0;$i -lt 20;$i++){ $c=New-Object Net.Sockets.TcpClient; try{ $c.Connect('127.0.0.1',80); $c.Close(); $ok=$true; break }catch{ Start-Sleep -Seconds 1 } }; if($ok){ Write-Host 'Apache ready (127.0.0.1:80).' } else { Write-Host 'WARNING: Apache NOT ready on 127.0.0.1:80 - FastDL moze biti nedostupan.' }"

echo Rotating old logs...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\tools\rotate-logs.ps1"

rem HIGH prioritet: umanjuje ~97ms OS scheduling stallove (Windows desktop).
rem -condebug je uklonjen: qconsole.log je rastao do 725 MB.
rem Watchdog: ako HLDS padne (npr. mapa sa previse precache modela), loop ga
rem automatski restartuje posle 5s. Za zaustavljanje zatvori ovaj prozor.
:server_loop
echo [%date% %time%] Starting ReHLDS PUBLIC server (HIGH priority)...
rem -heapsize 131072 (128 MB): bez ovoga velike CS:GO mape (csgo_dust2_new,
rem csgo_dust20, csgo_dust3) padaju sa "Cache_TryAlloc ... greater then free hunk".
rem Podrazumevana mapa je aimbotz (trening pucanja). Za dust2 promeni +map aimbotz u +map de_dust2.
start "" /HIGH /WAIT hlds.exe -console -game cstrike +port 27015 +map aimbotz +maxplayers 16 -norestart +sys_ticrate 1000 -heapsize 131072
echo [%date% %time%] HLDS exited (code %errorlevel%). Restarting za 5s... (Ctrl+C ili zatvori prozor da zaustavis)
timeout /t 5 /nobreak >nul
goto server_loop
