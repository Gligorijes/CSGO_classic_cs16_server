# Backup csgo_mod MySQL database + local secret.cfg.
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File tools\backup-db.ps1 [-Keep 14]
param(
    [int]$Keep = 14
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$secretPath = Join-Path $root 'hlds\cstrike\secret.cfg'
$cfgPath = Join-Path $root 'hlds\cstrike\addons\amxmodx\configs\csgo_mod.cfg'

function Get-CfgValue([string]$file, [string]$key) {
    if (-not (Test-Path -LiteralPath $file)) { return $null }
    $m = Select-String -Path $file -Pattern ('^\s*' + [regex]::Escape($key) + '\s+"([^"]*)"') | Select-Object -Last 1
    if ($m) { return $m.Matches[0].Groups[1].Value }
    return $null
}

$dbHost = '127.0.0.1'
$dbUser = Get-CfgValue $secretPath 'csgo_sql_user'
$dbPass = Get-CfgValue $secretPath 'csgo_sql_pass'
$dbName = Get-CfgValue $secretPath 'csgo_sql_db'
if (-not $dbUser) { $dbUser = Get-CfgValue $cfgPath 'csgo_sql_user' }
if (-not $dbPass) { $dbPass = Get-CfgValue $cfgPath 'csgo_sql_pass' }
if (-not $dbName) { $dbName = Get-CfgValue $cfgPath 'csgo_sql_db' }
if (-not $dbUser) { $dbUser = 'root' }
if (-not $dbPass) { $dbPass = '' }
if (-not $dbName) { $dbName = 'csgo_mod' }

$dumpCandidates = @(
    'C:\xampp\mysql\bin\mysqldump.exe',
    (Join-Path $root 'tools\mariadb\bin\mysqldump.exe')
)
$mysqldump = $dumpCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $mysqldump) {
    $cmd = Get-Command mysqldump.exe -ErrorAction SilentlyContinue
    if ($cmd) { $mysqldump = $cmd.Source }
}
if (-not $mysqldump) { throw 'mysqldump.exe nije nadjen (XAMPP ili tools\mariadb).' }

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$dbDir = Join-Path $root 'backups\db'
$secDir = Join-Path $root 'backups\secrets'
New-Item -ItemType Directory -Force -Path $dbDir, $secDir | Out-Null

$outFile = Join-Path $dbDir ("csgo_mod-$stamp.sql")
$tmpCnf = Join-Path $env:TEMP ("csgo-backup-$stamp.cnf")

# Credentials go through a temporary option file (not on the command line).
$cnf = @"
[client]
host=$dbHost
user=$dbUser
password="$dbPass"
default-character-set=utf8mb4
"@
[System.IO.File]::WriteAllText($tmpCnf, $cnf, (New-Object System.Text.UTF8Encoding($false)))

try {
    & $mysqldump "--defaults-extra-file=$tmpCnf" --single-transaction --routines --triggers --hex-blob --result-file="$outFile" $dbName
    if ($LASTEXITCODE -ne 0) { throw "mysqldump je vratio exit code $LASTEXITCODE" }
} finally {
    Remove-Item -LiteralPath $tmpCnf -Force -ErrorAction SilentlyContinue
}

if (-not (Test-Path -LiteralPath $outFile) -or (Get-Item -LiteralPath $outFile).Length -lt 100) {
    throw 'DB dump je prazan ili nije napravljen.'
}

# Backup local secrets (gitignored) so rcon/DB credentials survive disk loss.
if (Test-Path -LiteralPath $secretPath) {
    Copy-Item -LiteralPath $secretPath -Destination (Join-Path $secDir "secret-$stamp.cfg") -Force
}

# Rotation
Get-ChildItem -LiteralPath $dbDir -Filter 'csgo_mod-*.sql' | Sort-Object LastWriteTime -Descending |
    Select-Object -Skip $Keep | Remove-Item -Force -ErrorAction SilentlyContinue
Get-ChildItem -LiteralPath $secDir -Filter 'secret-*.cfg' | Sort-Object LastWriteTime -Descending |
    Select-Object -Skip $Keep | Remove-Item -Force -ErrorAction SilentlyContinue

$size = [math]::Round((Get-Item -LiteralPath $outFile).Length / 1KB, 1)
Write-Host "DB backup OK: $outFile ($size KB)"
