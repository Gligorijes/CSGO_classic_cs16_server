@echo off
cd /d "%~dp0"
title CS 1.6 ReHLDS (primary)
echo Starting ReHLDS server...
hlds.exe -console -game cstrike -condebug +ip 127.0.0.1 +port 27015 +map de_dust2 +maxplayers 16 -norestart +sys_ticrate 1000
pause
