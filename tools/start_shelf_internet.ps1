# Restart this computer's private preview. The APK pins the host and key.
$ErrorActionPreference = 'Stop'
Push-Location -LiteralPath (Join-Path $PSScriptRoot '..')
$tunnel = $null
try {
    $config = Get-Content build/internet.json -Raw | ConvertFrom-Json
    $key = Get-Content "$env:LOCALAPPDATA/HadalPreview/internet.json" -Raw | ConvertFrom-Json
    if ($config.SHELF_HOST -notmatch '^[a-z0-9-]+\.ngrok-free\.dev$' -or
        $key.n -cne $config.SHELF_MODULUS -or $key.access -cne $config.SHELF_ACCESS) {
        throw 'Host configuration changed. Rebuild the preview first.'
    }
    $tunnel = Start-Process -FilePath 'ngrok.exe' -WindowStyle Hidden -PassThru -ArgumentList @(
        'http','http://127.0.0.1:18789','--inspect=false',"--url=https://$($config.SHELF_HOST)"
    )
    Start-Sleep -Seconds 5
    if ($tunnel.HasExited) { throw 'Tunnel failed to start. Check for an existing session.' }
    dart --packages=.dart_tool/package_config.json server/internet_preview.dart
} finally {
    if ($tunnel -and !$tunnel.HasExited) { $tunnel.Kill() }
    Pop-Location
}
