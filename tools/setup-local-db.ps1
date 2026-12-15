# setup-local-db.ps1 - lokalni MariaDB setup za CS:GO remake server
# Radi bez XAMPP-a i bez admin prava (korisnicki folder).
#
#   1. raspakuje mariadb.zip u .\tools\mariadb (ako vec nije)
#   2. inicijalizuje data direktorijum (root bez lozinke = XAMPP default)
#   3. startuje mysqld na 127.0.0.1:3306
#   4. kreira bazu csgo_mod (tabele same prave pluini pri bootu)
#
# Pokretanje:
#   powershell -ExecutionPolicy Bypass -File tools\setup-local-db.ps1

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$mdbRoot = Join-Path $PSScriptRoot "mariadb"
$dataDir = Join-Path $mdbRoot "data"
$dbName = "csgo_mod"

Write-Host "[DB] MariaDB root: $mdbRoot"

# ---- 1. raspakivanje ----
if (-not (Test-Path "$mdbRoot\bin\mysqld.exe")) {
    $zip = Join-Path $PSScriptRoot "mariadb.zip"

    if (-not (Test-Path $zip)) {
        Write-Host "[DB] Poruka: stavite mariadb-10.11.20-winx64.zip u tools\ folder."
        exit 1
    }

    Write-Host "[DB] Raspakujem MariaDB ..."
    Expand-Archive -Path $zip -DestinationPath $mdbRoot -Force
}

if (-not (Test-Path "$mdbRoot\bin\mysqld.exe")) {
    Write-Host "[DB] GRESKA: mysqld.exe nije nadjen u $mdbRoot\bin."
    exit 1
}

# ---- 2. inicijalizacija data dir-a ----
if (-not (Test-Path "$dataDir\mysql")) {
    Write-Host "[DB] Inicijalizujem data direktorijum (root bez lozinke) ..."
    & "$mdbRoot\bin\mariadb-install-db.exe" --datadir="$dataDir" --password-root="" 2>&1 | Out-Null

    if (-not (Test-Path "$dataDir\mysql")) {
        Write-Host "[DB] GRESKA: inicijalizacija nije uspela."
        exit 1
    }
}

# ---- 3. start mysqld ----
$conn = Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue

if (-not $conn) {
    Write-Host "[DB] Pokrecem mysqld ..."
    Start-Process -FilePath "$mdbRoot\bin\mysqld.exe" -ArgumentList "--datadir=$dataDir","--port=3306","--bind-address=127.0.0.1" -WorkingDirectory $mdbRoot -WindowStyle Hidden

    $ok = $false
    foreach ($i in 1..30) {
        Start-Sleep -Seconds 1
        if (Get-NetTCPConnection -LocalPort 3306 -State Listen -ErrorAction SilentlyContinue) { $ok = $true; break }
    }

    if (-not $ok) {
        Write-Host "[DB] GRESKA: mysqld se ne javlja na 3306. Pogledaj $dataDir\*.err"
        exit 1
    }
} else {
    Write-Host "[DB] mysqld vec radi na 3306."
}

# ---- 4. baza ----
& "$mdbRoot\bin\mysql.exe" -u root -h 127.0.0.1 -e "CREATE DATABASE IF NOT EXISTS $dbName CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;"

if ($LASTEXITCODE -ne 0) {
    Write-Host "[DB] GRESKA: kreiranje baze nije uspelo."
    exit 1
}

Write-Host "[DB] Baza '$dbName' spremna. Tabele se kreiraju pri prvom bootu servera."
Write-Host "[DB] Gotovo."