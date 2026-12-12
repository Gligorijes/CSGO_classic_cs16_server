<#
.SYNOPSIS
    Phase 5: external security verification for the FastDL host.

.DESCRIPTION
    Checks that FastDL serves game assets but denies configs/addons/phpMyAdmin.

    IMPORTANT: this script only proves what the machine it runs on can reach.
    To prove the server is reachable from the internet (and that the router/
    firewall is configured), run it from a machine on a DIFFERENT network, e.g.
    a laptop on mobile tethering. A phone cannot run PowerShell directly, so
    "run from phone" is not accurate — copy the .ps1 to a laptop/remote PC that
    uses mobile data instead.

    The public IP printed below is the IP of the TEST MACHINE, not the server.
    Compare it manually with the server's public IP and confirm they differ.
#>

param(
    [string]$Server = "http://89.216.172.186:8080"
)

$results = @()

Write-Host "=== Phase 5 External Verification ===" -ForegroundColor Cyan
Write-Host "Target: $Server" -ForegroundColor Yellow

try {
    $myIp = Invoke-RestMethod -Uri 'https://api.ipify.org' -TimeoutSec 5
    Write-Host "Test machine public IP: $myIp" -ForegroundColor Yellow
} catch {
    Write-Host "Test machine public IP: unknown ($($_.Exception.Message))" -ForegroundColor DarkYellow
}

Write-Host ""

function Test-Url($url, $description, $expectedCodes = @(403, 404)) {
    try {
        $response = Invoke-WebRequest -Uri $url -Method Head -TimeoutSec 10 -ErrorAction Stop
        $code = $response.StatusCode
        if ($expectedCodes -contains $code) {
            Write-Host "[PASS] $description - HTTP $code" -ForegroundColor Green
            return $true
        } else {
            Write-Host "[FAIL] $description - HTTP $code (expected $($expectedCodes -join '/'))" -ForegroundColor Red
            return $false
        }
    } catch {
        $code = $_.Exception.Response.StatusCode.value__
        if ($expectedCodes -contains $code) {
            Write-Host "[PASS] $description - HTTP $code" -ForegroundColor Green
            return $true
        } else {
            Write-Host "[FAIL] $description - $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
}

# Test 1: phpMyAdmin should NOT be accessible
Test-Url "$Server/phpmyadmin" "phpMyAdmin"

# Test 2: secret.cfg should NOT be accessible
Test-Url "$Server/cstrike/secret.cfg" "secret.cfg"

# Test 3: server.cfg should NOT be accessible
Test-Url "$Server/cstrike/server.cfg" "server.cfg"

# Test 4: addons folder should be denied
Test-Url "$Server/cstrike/addons/" "addons folder"

# Test 5: configs folder should be denied
Test-Url "$Server/cstrike/addons/amxmodx/configs/" "configs folder"

# Test 6: directory listing should be denied (Options -Indexes)
Test-Url "$Server/cstrike/" "directory listing" @(403, 404)

# Test 7: FastDL should work for maps/models
Test-Url "$Server/cstrike/maps/de_dust2.bsp" "FastDL map (should be 200/304)" @(200, 304)
Test-Url "$Server/cstrike/models/player/arctic/arctic.mdl" "FastDL model (should be 200/304)" @(200, 304)

Write-Host ""
Write-Host "=== Summary ===" -ForegroundColor Cyan
Write-Host "If ANY security test shows [FAIL] with 200 OK -> SECURITY ISSUE" -ForegroundColor Red
Write-Host "Fix: check Apache config (Options -Indexes + FilesMatch allowlist), restart Apache, re-test." -ForegroundColor Yellow
