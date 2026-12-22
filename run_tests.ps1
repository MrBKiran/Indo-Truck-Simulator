# Runs every automated check: the starter's 17 Godot checks, the Phase 1 to 4, look-pass and road-quality Godot suites, the
# Python reference examples and the map pipeline tests.
# Usage (PowerShell, from this folder):   .\run_tests.ps1
#         .\run_tests.ps1 -Godot "C:\path\to\Godot_v4.8-stable_win64_console.exe"
#         .\run_tests.ps1 -Jobs 1        one suite at a time (slower, for a very busy or small computer)
# The Godot path is also read from the GODOT environment variable, then from PATH, then from ..\tools\godot\.
# The suites do not depend on each other (each uses its own scratch save files), so up to three run side by side. Every
# suite still runs in full, and its whole output is printed when it ends.
# These checks run without a window. They do not measure graphics speed (use the B key, tools\bench_runner.gd or
# tools\road_bench.gd).
param([string]$Godot = $env:GODOT, [int]$Jobs = 3)

$root = $PSScriptRoot
if (-not $Godot) {
    $onPath = Get-Command godot -ErrorAction SilentlyContinue
    if ($onPath) { $Godot = $onPath.Source }
}
if (-not $Godot) {
    $local = Join-Path $root "..\..\tools\godot\Godot_v4.8-stable_win64_console.exe"
    if (Test-Path $local) { $Godot = (Resolve-Path $local).Path }
}
if (-not $Godot -or -not (Test-Path $Godot)) {
    Write-Host "Godot console executable not found. Pass -Godot <path> or set the GODOT environment variable." -ForegroundColor Red
    exit 2
}

# The photo textures must be imported once before any scene can load them (the editor does this by itself).
if (Test-Path (Join-Path $root "textures")) {
    Write-Host "== importing textures (only new or changed files)" -ForegroundColor Cyan
    & $Godot --headless --path $root --import | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Host "Texture import failed." -ForegroundColor Red; exit 1 }
}

# Longest first, so the slots stay busy until the end.
$queue = New-Object System.Collections.Queue
$q = '"' + $root + '"'
# tests_phase3.gd times the traffic code with a stopwatch, so it runs by itself: other suites would slow it down.
$queue.Enqueue(@{ name = "tests_phase3.gd"; exe = $Godot; args = "--headless --path $q --script res://tests_phase3.gd"; alone = $true })
$queue.Enqueue(@{ name = "tools\map test_pipeline (recompiles the NH 48 map twice)"; exe = "python"; args = "-I -m unittest discover -s tools/map -t tools/map -p test_pipeline.py" })
foreach ($s in @("tests_phase4.gd", "tests_phase2.gd", "tests_roads.gd", "tests_phase1.gd", "tests_look.gd", "tests.gd")) {
    $queue.Enqueue(@{ name = $s; exe = $Godot; args = "--headless --path $q --script res://$s" })
}
$queue.Enqueue(@{ name = "tools\map test_geo"; exe = "python"; args = "-I -m unittest discover -s tools/map -t tools/map -p test_geo.py" })
$queue.Enqueue(@{ name = "tools\map test_alignment_dem"; exe = "python"; args = "-I -m unittest discover -s tools/map -t tools/map -p test_alignment_dem.py" })
foreach ($s in @("acceptance.py", "acceptance_phase1.py")) {
    $queue.Enqueue(@{ name = $s; exe = "python"; args = "-I $s" })
}

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("indo_truck_tests_" + $PID)
New-Item -ItemType Directory -Force $tmp | Out-Null
$running = @()
$failed = @()
$n = 0
$clock = [Diagnostics.Stopwatch]::StartNew()
while ($queue.Count -gt 0 -or $running.Count -gt 0) {
    while ($queue.Count -gt 0 -and $running.Count -lt [Math]::Max(1, $Jobs)) {
        if (($queue.Peek().alone -and $running.Count -gt 0) -or ($running.Count -gt 0 -and $running[0].alone)) { break }
        $t = $queue.Dequeue()
        $n++
        $t.done = $false
        $t.out = Join-Path $tmp "$n.out"
        $t.err = Join-Path $tmp "$n.err"
        $t.proc = Start-Process -FilePath $t.exe -ArgumentList $t.args -WorkingDirectory $root -NoNewWindow -PassThru -RedirectStandardOutput $t.out -RedirectStandardError $t.err
        $null = $t.proc.Handle                       # keeps the exit code readable after the process ends
        $t.start = $clock.Elapsed.TotalSeconds
        $running += $t
    }
    Start-Sleep -Milliseconds 150
    foreach ($t in $running) {
        if (-not $t.proc.HasExited) { continue }
        $t.proc.WaitForExit()
        $code = $t.proc.ExitCode
        Write-Host ("== {0}   ({1:N0} s, exit {2})" -f $t.name, ($clock.Elapsed.TotalSeconds - $t.start), $code) -ForegroundColor Cyan
        Get-Content $t.out -Encoding UTF8 | Out-Host
        Get-Content $t.err -Encoding UTF8 | Out-Host
        if ($code -ne 0) { $failed += $t.name }
        $t.done = $true                              # only a suite that has been reported leaves the list
    }
    $running = @($running | Where-Object { -not $_.done })
}
Get-ChildItem $tmp -File | Remove-Item -Force
Remove-Item $tmp -Force

Write-Host ("{0} suites in {1:N0} s" -f $n, $clock.Elapsed.TotalSeconds)
if ($failed.Count -gt 0) {
    Write-Host ("FAILED: " + ($failed -join ", ")) -ForegroundColor Red
    exit 1
}
Write-Host "All suites passed." -ForegroundColor Green
exit 0
