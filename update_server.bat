@echo off
cd /d C:\cs16_server\steamcmd
steamcmd.exe +@sSteamCmdForcePlatformType windows +force_install_dir C:\cs16_server\hlds +login anonymous +app_update 70 validate +app_set_config 90 mod cstrike +app_update 90 validate +quit
pause