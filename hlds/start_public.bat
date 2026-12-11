@echo off
cd /d "%~dp0"
title CS 1.6 ReHLDS (PUBLIC)
echo Checking MySQL (XAMPP)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p=Get-Process mysqld -ErrorAction SilentlyContinue; if(-not $p){ Write-Host 'Starting MySQL...'; Start-Process 'C:\xampp\mysql_start.bat' -WorkingDirectory 'C:\xampp' -WindowStyle Hidden; Start-Sleep -Seconds 4 } else { Write-Host 'MySQL already running.' }"
echo Checking Apache (FastDL)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p=Get-Process httpd -ErrorAction SilentlyContinue; if(-not $p){ Write-Host 'Starting Apache...'; Start-Process 'C:\xampp\apache_start.bat' -WorkingDirectory 'C:\xampp' -WindowStyle Hidden; Start-Sleep -Seconds 3 } else { Write-Host 'Apache already running.' }"
echo Starting ReHLDS PUBLIC server (HIGH priority = hitreg)...
rem HIGH prioritet: mereni su ~97ms OS scheduling stallovi svakih ~45s
rem na radnoj masini (Windows + remote/desktop apps) koji uzrokuju
rem propustene tickove i "lost" hitove. HIGH prioritet znatno smanjuje ovo.
start "" /HIGH hlds.exe -console -game cstrike -condebug +port 27015 +map de_dust2 +maxplayers 16 -norestart +sys_ticrate 1000
pause
