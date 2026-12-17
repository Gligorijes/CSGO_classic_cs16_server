# Deploy-local.ps1 - compile plugins, sync FastDL/web, backup DB and restart server.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tools\deploy-local.ps1 [-SkipCompile] [-SkipSync] [-SkipBackup] [-NoRestart]
param(
    [switch]$SkipCompile,
    [switch]$SkipSync,
    [switch]$SkipBackup,
    [switch]$NoRestart
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$hlds = Join-Path $root 'hlds'
$cstrike = Join-Path $hlds 'cstrike'
$scripting = Join-Path $cstrike 'addons\amxmodx\scripting'
$fastdl = 'C:\xampp\htdocs\cstrike'
$webDst = 'C:\xampp\htdocs\csgo'

if (-not $SkipCompile) {
    Write-Host '[deploy] Compiling plugins...'
    & cmd.exe /c "cd /d `"$scripting`" && compile_all.bat" | Select-Object -Last 4
    if ($LASTEXITCODE -ne 0) { throw "compile_all.bat failed ($LASTEXITCODE)" }
}

if (-not $SkipSync) {
    Write-Host '[deploy] Syncing FastDL...'
    $dirs = 'classes','events','gfx','maps','models','motd','overviews','resource','sound','sprites'
    foreach ($d in $dirs) {
        $src = Join-Path $cstrike $d
        $dst = Join-Path $fastdl $d
        if (Test-Path -LiteralPath $src) {
            robocopy $src $dst /E /NDL /NJH /NJS /NP /R:1 /W:1 | Out-Null
            if ($LASTEXITCODE -gt 7) { throw "robocopy failed for $d ($LASTEXITCODE)" }
        }
    }
    robocopy $cstrike $fastdl *.wad *.txt *.ico *.tga /NDL /NJH /NJS /NP /R:1 /W:1 | Out-Null
    if ($LASTEXITCODE -gt 7) { throw "robocopy top-level failed ($LASTEXITCODE)" }

    if (Test-Path -LiteralPath (Join-Path $root 'web')) {
        Write-Host '[deploy] Syncing web panel...'
        New-Item -ItemType Directory -Force -Path $webDst | Out-Null
        Get-ChildItem -LiteralPath (Join-Path $root 'web') -File | Where-Object {
            $_.Name -notin @('config.php', 'config.sample.php', '.gitignore')
        } | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $webDst $_.Name) -Force
        }
        # Ukloni zastarele PHP stranice koje vise nisu u repo web/ (ne diraj config.php)
        Get-ChildItem -LiteralPath $webDst -File | Where-Object {
            $_.Name -like '*.php' -and $_.Name -ne 'config.php' -and -not (Test-Path -LiteralPath (Join-Path $root ("web\" + $_.Name)))
        } | Remove-Item -Force -ErrorAction SilentlyContinue
    }
}

if (-not $SkipBackup) {
    Write-Host '[deploy] Backing up database...'
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'backup-db.ps1')
    if ($LASTEXITCODE -ne 0) { throw "backup-db.ps1 failed ($LASTEXITCODE)" }
}

if (-not $NoRestart) {
    Write-Host '[deploy] Restarting server...'
    $cmds = Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'cmd.exe' -and $_.CommandLine -match 'start_public\.bat' }
    foreach ($c in $cmds) { taskkill /F /T /PID $c.ProcessId | Out-Null }
    Get-Process hlds -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 2

    # WMI Create detachuje proces od ove shell sesije (prezivi izlaz skripte)
    $cmdLine = 'cmd.exe /c "' + (Join-Path $hlds 'start_public.bat') + '"'
    $res = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $cmdLine }
    if ($res.ReturnValue -ne 0) { throw "Failed to start server process (WMI code $($res.ReturnValue))" }

    $ok = $false
    for ($i = 0; $i -lt 50; $i++) {
        Start-Sleep -Milliseconds 750
        if (Get-NetUDPEndpoint -LocalPort 27015 -ErrorAction SilentlyContinue) { $ok = $true; break }
    }
    if ($ok) { Write-Host '[deploy] Server is up on UDP 27015.' } else { Write-Warning 'Server did not open UDP 27015 within 30s.' }
}

Write-Host '[deploy] Done.'
