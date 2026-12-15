# rotate-logs.ps1 - arhivira velike HLDS/AMXX logove pre starta servera.
# Pokrece se iz hlds\start_*.bat. Ne dira aktivne fajlove ako su mali.

$ErrorActionPreference = "SilentlyContinue"

$root = Split-Path -Parent $PSScriptRoot
$hlds = Join-Path $root "hlds"
$logs = Join-Path $hlds "logs"
$amxxLogs = Join-Path $hlds "cstrike\addons\amxmodx\logs"

New-Item -ItemType Directory -Path $logs -Force | Out-Null

function Archive-File([string]$path, [string]$destinationDir) {
    if (-not (Test-Path $path)) { return }

    $item = Get-Item $path
    if ($item.Length -lt 20MB) { return }

    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $name = [IO.Path]::GetFileNameWithoutExtension($item.Name)
    $ext = $item.Extension
    $dest = Join-Path $destinationDir ("{0}-{1}{2}" -f $name, $stamp, $ext)

    Move-Item -Path $path -Destination $dest -Force
    Write-Host "[logs] archived $($item.Name) -> $dest"
}

# qconsole raste samo sa -condebug; sada ga vise ne palimo, ali arhiviraj stari.
Archive-File (Join-Path $hlds "qconsole.log") $logs
Archive-File (Join-Path $hlds "cstrike\qconsole.log") $logs

# Custom error/bench logovi
Archive-File (Join-Path $amxxLogs "csgo-error.log") $logs
Archive-File (Join-Path $amxxLogs "bench.log") $logs

# Obrisi arhive starije od 14 dana
$cutoff = (Get-Date).AddDays(-14)
Get-ChildItem $logs -File | Where-Object { $_.LastWriteTime -lt $cutoff } | Remove-Item -Force

# Obrisi crash dumpove starije od 7 dana (veliki su)
$dumpCutoff = (Get-Date).AddDays(-7)
Get-ChildItem $hlds -Filter "*.mdmp" -File | Where-Object { $_.LastWriteTime -lt $dumpCutoff } | Remove-Item -Force
