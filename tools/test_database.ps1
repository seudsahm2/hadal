# Local PostgreSQL only. No credentials, ports or data from an existing instance.
param(
    [string]$Bin = 'C:\Program Files\PostgreSQL\17\bin',
    [string[]]$Tests = @('guest_boundaries', 'race_results', 'race_counts', 'race_pairs', 'ratings', 'race_records', 'pilot_profile', 'leaderboards', 'compare_pilots', 'friends', 'reports', 'rivals', 'cloud_saves', 'delete_account')
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$parent = [IO.Path]::GetFullPath((Join-Path $root 'build'))
$work = Join-Path $parent ('database-test-' + [guid]::NewGuid().ToString('N'))
$cluster = Join-Path $work 'data'
$log = Join-Path $work 'pg.log'
# Below the range Windows gives other programs, and free right now.
do {
    $port = Get-Random -Minimum 20000 -Maximum 49000
    $probe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $port)
    try { $probe.Start(); $free = $true } catch { $free = $false } finally { $probe.Stop() }
} until ($free)
$oldPass = $env:PGPASSWORD
$oldPath = $env:PATH
$running = $false
New-Item -ItemType Directory -Path $work | Out-Null
Push-Location $root
try {
    # Tests start pgbench themselves, by paths from the repository root.
    $env:PATH = "$Bin;$env:PATH"
    $env:PGPASSWORD = [guid]::NewGuid().ToString('N')
    $pw = Join-Path $work 'bootstrap'
    Set-Content -LiteralPath $pw -Value $env:PGPASSWORD -Encoding ascii
    & "$Bin\initdb.exe" -D $cluster -U shelf_test --auth=scram-sha-256 "--pwfile=$pw" -E UTF8 --locale=C --no-sync
    if ($LASTEXITCODE) { throw 'initdb failed' }
    Remove-Item -LiteralPath $pw
    # Avoid passing the calling PowerShell pipeline to the database process.
    $options = '-D "{0}" -l "{1}" -o "-h 127.0.0.1 -p {2}" -w start' -f $cluster,$log,$port
    $ctl = Start-Process -FilePath "$Bin\pg_ctl.exe" -ArgumentList $options -WindowStyle Hidden -PassThru
    $ctl.WaitForExit()
    if ($ctl.ExitCode) {
        Get-Content -LiteralPath $log -ErrorAction SilentlyContinue | Write-Host
        throw 'Local test database did not start'
    }
    $running = $true
    $records = (Join-Path $work 'records.sql').Replace('\', '/')
    if ($Tests -contains 'race_records') {
        $sql = & dart --packages=.dart_tool/package_config.json tools/race_record_sql.dart
        if ($LASTEXITCODE) { throw 'Could not build the host records' }
        [IO.File]::WriteAllLines($records, [string[]]$sql)
    }
    foreach ($name in $Tests) {
        & "$Bin\createdb.exe" -h 127.0.0.1 -p $port -U shelf_test -w $name
        if ($LASTEXITCODE) { throw "Could not create the $name database" }
        & "$Bin\psql.exe" -X -q -h 127.0.0.1 -p $port -U shelf_test -d $name -w -v "records=$records" -f (Join-Path $root "supabase/tests/$name.psql")
        if ($LASTEXITCODE) { throw "$name failed" }
    }
} finally {
    Pop-Location
    $env:PATH = $oldPath
    $env:PGPASSWORD = $oldPass
    if ($running) {
        & "$Bin\pg_ctl.exe" -D $cluster -m fast -w stop
        if ($LASTEXITCODE) { throw 'Could not stop temporary PostgreSQL cluster' }
    }
    $resolved = (Resolve-Path -LiteralPath $work).Path
    if ($resolved -eq $work -and (Split-Path -Parent $resolved) -eq $parent -and
        (Split-Path -Leaf $resolved) -match '^database-test-[0-9a-f]{32}$' -and
        !(Test-Path -LiteralPath (Join-Path $cluster 'postmaster.pid'))) {
        Remove-Item -Recurse -Force -LiteralPath $resolved
    }
}
