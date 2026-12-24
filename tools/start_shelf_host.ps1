# Connect authorized Android devices to a private local HADAL test.
# Stop the host with Ctrl+C. Never expose this development port to a LAN.
param([Parameter(Mandatory=$true)][string[]]$Devices)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$owned = @()
Push-Location -LiteralPath $root
try {
    if (!(Test-Path -LiteralPath 'dart_defines.json')) { throw 'Missing Supabase publishable client settings.' }
    foreach ($serial in ($Devices | Select-Object -Unique)) {
        if ($serial -notmatch '^[a-zA-Z0-9_.-]+$' -or (adb -s $serial get-state) -ne 'device') {
            throw 'Connect and authorize the listed phones before starting the host.'
        }
        $paths = adb -s $serial reverse --list
        if ($LASTEXITCODE) { throw 'Cannot check existing USB tunnels.' }
        if ($paths -match '\s+tcp:8787\s+tcp:8787\s*$') { continue }
        adb -s $serial reverse --no-rebind tcp:8787 tcp:8787
        if ($LASTEXITCODE) { throw 'Could not reserve USB port 8787.' }
        $owned += $serial
    }
    dart --packages=.dart_tool/package_config.json server/local_battle.dart
    if ($LASTEXITCODE) { throw 'Shelf host exited with an error.' }
} finally {
    foreach ($serial in $owned) {
        $paths = adb -s $serial reverse --list
        if ($paths -match '\s+tcp:8787\s+tcp:8787\s*$') {
            adb -s $serial reverse --remove tcp:8787
        }
    }
    Pop-Location
}
