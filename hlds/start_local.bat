@echo off
cd /d "%~dp0"
title CS 1.6 ReHLDS (LOCAL)
echo Checking MySQL (XAMPP)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p=Get-Process mysqld -ErrorAction SilentlyContinue; if(-not $p){ Write-Host 'Starting MySQL...'; Start-Process 'C:\xampp\mysql_start.bat' -WorkingDirectory 'C:\xampp' -WindowStyle Hidden; Start-Sleep -Seconds 4 } else { Write-Host 'MySQL already running.' }"
echo Starting ReHLDS LOCAL server (HIGH priority = hitreg)...
rem HIGH prioritet: mereni su ~97ms OS scheduling stallovi svakih ~45s
rem na radnoj masini (Windows + remote/desktop apps) koji uzrokuju
rem propustene tickove i "lost" hitove. HIGH prioritet znatno smanjuje ovo.
start "" /HIGH hlds.exe -console -game cstrike -condebug +ip 127.0.0.1 +port 27015 +map de_dust2 +maxplayers 16 -norestart +sys_ticrate 1000
pause
