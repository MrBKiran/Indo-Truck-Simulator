# Runs every automated check: the starter's 17 Godot checks, the Phase 1, Phase 2, look-pass and Phase 3 Godot suites, the
# Python reference examples and the map pipeline tests.
# Usage (PowerShell, from this folder):   .\run_tests.ps1
#         .\run_tests.ps1 -Godot "C:\path\to\Godot_v4.8-stable_win64_console.exe"
# The Godot path is also read from the GODOT environment variable, then from PATH, then from ..\tools\godot\.
# These checks run without a window. They do not measure graphics speed (use the B key, tools\bench_runner.gd or
# tools\road_bench.gd).
param([string]$Godot = $env:GODOT)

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

$failed = @()
foreach ($suite in @("res://tests.gd", "res://tests_phase1.gd", "res://tests_phase2.gd", "res://tests_look.gd", "res://tests_phase3.gd")) {
    Write-Host "== $suite" -ForegroundColor Cyan
    & $Godot --headless --path $root --script $suite
    if ($LASTEXITCODE -ne 0) { $failed += $suite }
}
foreach ($py in @("acceptance.py", "acceptance_phase1.py")) {
    Write-Host "== $py" -ForegroundColor Cyan
    & python -I (Join-Path $root $py)
    if ($LASTEXITCODE -ne 0) { $failed += $py }
}
# The offline map pipeline: geometry helpers, elevation reader and the NH 48 compiler (recompiles twice, about 40 s).
Write-Host "== tools\map unit tests" -ForegroundColor Cyan
Push-Location $root
& python -I -m unittest discover -s tools/map -t tools/map
if ($LASTEXITCODE -ne 0) { $failed += "tools/map unit tests" }
Pop-Location

if ($failed.Count -gt 0) {
    Write-Host ("FAILED: " + ($failed -join ", ")) -ForegroundColor Red
    exit 1
}
Write-Host "All suites passed." -ForegroundColor Green
exit 0
