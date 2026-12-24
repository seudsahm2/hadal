# Read-only preview checks. No player records, tokens, or project URLs are printed.
$ErrorActionPreference = 'Stop'
$cfg = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../dart_defines.json') -Raw | ConvertFrom-Json
$uri = [uri]$cfg.SUPABASE_URL
if ($uri.Scheme -ne 'https' -or $uri.Host -notmatch '^[a-z0-9]{20}\.supabase\.co$' -or !$cfg.SUPABASE_ANON_KEY) {
    throw 'Check the configured Supabase URL and client key.'
}
$root = 'https://' + $uri.Host
$headers = @{apikey=$cfg.SUPABASE_ANON_KEY}
if ($cfg.SUPABASE_ANON_KEY -match '^eyJ') {
    $headers.Authorization = 'Bearer ' + $cfg.SUPABASE_ANON_KEY
}
function Invoke-HadalReadCheck([string]$path,[string]$method) {
    try {
        $response = Invoke-WebRequest -Uri ($root+$path) -Headers $headers -TimeoutSec 12 -MaximumRedirection 0 -Method $method
        Write-Host "$method $path $($response.StatusCode)"
        if ($path.StartsWith('/rest/')) {
            $script:errorsSeen++
            Write-Host 'Expected the unauthenticated table request to be denied.'
        } elseif ($path -eq '/auth/v1/settings') {
            $providers = ($response.Content | ConvertFrom-Json).external
            Write-Host "Guest $($providers.anonymous_users) | Google $($providers.google) | Apple $($providers.apple)"
        }
    } catch {
        if ($path.StartsWith('/rest/') -and [int]$_.Exception.Response.StatusCode -eq 401) {
            Write-Host "$method $path 401 (private as expected)"
            return
        }
        $script:errorsSeen++
        Write-Host "$method $path failed $($_.Exception.Response.StatusCode) $($_.Exception.InnerException.SocketErrorCode)"
    }
}
$errorsSeen = 0
Invoke-HadalReadCheck '/auth/v1/settings' 'GET'
Invoke-HadalReadCheck '/rest/v1/profiles?select=id,callsign,elo_rating&limit=0' 'HEAD'
Invoke-HadalReadCheck '/rest/v1/matchmaking_queue?select=user_id,status,match_id&limit=0' 'HEAD'
Invoke-HadalReadCheck '/rest/v1/matches?select=id,player_a_id,player_b_id,map_seed,status&limit=0' 'HEAD'
Invoke-HadalReadCheck '/functions/v1/matchmake-elo' 'OPTIONS'
if ($errorsSeen) {throw "Some endpoint checks failed. Check the redacted statuses above."}
