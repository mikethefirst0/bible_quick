# Prints the adb id to use for a phone with the given hardware serial, or
# nothing when it is unreachable. A phone on wireless debugging has a changing
# ip:port, so it is found through mDNS and connected on demand.
# Usage: $id = & tools\resolve_phone.ps1 -Serial EQUS8HAMWCINX8CM
param([Parameter(Mandatory = $true)][string]$Serial)

function Get-OnlineIds {
    @(cmd /c "adb devices 2>&1") | ForEach-Object {
        if ($_ -match '^(\S+)\s+device\s*$') { $Matches[1] }
    }
}

function Find-Id {
    $ids = @(Get-OnlineIds)
    if ($ids -contains $Serial) { return $Serial }
    foreach ($id in $ids) {
        # Wireless ids do not equal the serial: ask the device itself.
        $actual = (@(cmd /c "adb -s $id shell getprop ro.serialno 2>&1") -join '').Trim()
        if ($actual -eq $Serial) { return $id }
    }
}

$found = Find-Id
if ($found) { return $found }

# mDNS may need a few seconds after the adb server starts.
for ($try = 1; $try -le 5; $try++) {
    $pattern = "^adb-$([regex]::Escape($Serial))-\S*\s+_adb-tls-connect\._tcp\S*\s+(\S+:\d+)"
    $targets = @(cmd /c "adb mdns services 2>&1") | ForEach-Object {
        if ($_ -match $pattern) { $Matches[1] }
    } | Select-Object -Unique
    foreach ($target in $targets) {
        cmd /c "adb connect $target 2>&1" | Out-Null
        Start-Sleep -Seconds 2
        $found = Find-Id
        if ($found) { return $found }
    }
    Start-Sleep -Seconds 2
}
