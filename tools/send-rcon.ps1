# Send-Rcon.ps1 - sends an RCON command to a local HLDS/ReHLDS server (HL protocol).
# Usage:
#   .\send-rcon.ps1 -Command "status" -Password "rcon_pass"
#   .\send-rcon.ps1 -Command "amx_bench" -Password "pass" -Port 27015
# HL rcon handshake: challenge rcon -> rcon <challenge> <password> <command>  (UDP)
# NOTE: keep this file ASCII-only so Windows PowerShell 5.1 parses it correctly.
param(
    [Parameter(Mandatory = $true)][string]$Command,
    [string]$Password = "localtest",
    [string]$Ip = "127.0.0.1",
    [int]$Port = 27015,
    [int]$TimeoutSec = 3
)

$udp = [System.Net.Sockets.UdpClient]::new()
$udp.Client.ReceiveTimeout = $TimeoutSec * 1000
$udp.Connect($Ip, $Port)

function Send-Info([string]$text) {
    $bytes = [System.Text.Encoding]::ASCII.GetBytes($text)
    $packet = [byte[]]::new(4 + $bytes.Length)
    [Array]::Copy([byte[]](0xFF, 0xFF, 0xFF, 0xFF), 0, $packet, 0, 4)
    [Array]::Copy($bytes, 0, $packet, 4, $bytes.Length)
    [void]$udp.Send($packet, $packet.Length)
}

function Read-Replies {
    $replies = @()
    $endpoint = [System.Net.IPEndPoint]::new([System.Net.IPAddress]::Any, 0)

    try {
        while ($true) {
            $bytes = $udp.Receive([ref]$endpoint)
            if ($bytes.Length -gt 4) {
                $replies += [System.Text.Encoding]::ASCII.GetString($bytes, 4, $bytes.Length - 4).Trim()
            }
        }
    } catch {
        if ($replies.Count -eq 0) { $replies = @("(no response)") }
    }

    return $replies
}

Send-Info "challenge rcon`n"
$replies = Read-Replies
$challenge = ""

foreach ($r in $replies) {
    if ($r -match "challenge\s+rcon\s+(\d+)") {
        $challenge = $Matches[1]
        break
    }
    elseif ($r -match "^\s*(\d+)\s*$") {
        $challenge = $Matches[1]
    }
}

if (-not $challenge) {
    $udp.Close()
    Write-Output "(no challenge - server not responding or wrong port)"
    exit 1
}

Send-Info "rcon $challenge $Password $Command`n"
$result = Read-Replies
$udp.Close()
$result -join "`n"
