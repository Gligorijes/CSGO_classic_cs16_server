<#
.PHASE 5: External Security Verification
Run from PHONE on MOBILE DATA (not home WiFi)
Server IP: 89.216.172.186:8080
#>

$server = "http://89.216.172.186:8080"
$results = @()

Write-Host "=== Phase 5 External Verification ===" -ForegroundColor Cyan
Write-Host "Testing from: $(Invoke-RestMethod -Uri 'https://api.ipify.org' -TimeoutSec 5)" -ForegroundColor Yellow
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
Test-Url "$server/phpmyadmin" "phpMyAdmin"

# Test 2: secret.cfg should NOT be accessible
Test-Url "$server/cstrike/secret.cfg" "secret.cfg"

# Test 3: server.cfg should NOT be accessible  
Test-Url "$server/cstrike/server.cfg" "server.cfg"

# Test 4: addons folder should be denied
Test-Url "$server/cstrike/addons/" "addons folder"

# Test 5: configs folder should be denied
Test-Url "$server/cstrike/addons/amxmodx/configs/" "configs folder"

# Test 6: FastDL should work for maps/models
Test-Url "$server/cstrike/maps/de_dust2.bsp" "FastDL map (should be 200/304)" @(200, 304)
Test-Url "$server/cstrike/models/player/arctic/arctic.mdl" "FastDL model (should be 200/304)" @(200, 304)

Write-Host ""
Write-Host "=== Summary ===" -ForegroundColor Cyan
Write-Host "If ANY test shows [FAIL] with 200 OK -> SECURITY ISSUE" -ForegroundColor Red
Write-Host "Fix: Check Apache config, restart Apache, re-test" -ForegroundColor Yellow