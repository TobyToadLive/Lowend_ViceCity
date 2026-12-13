# night-run.ps1: the unattended first game session (user-authorised 12 Dec 2026 night: "cache on both GPUs yourself and do everything else").
# Phases, in order, each logged with times to <root>\Tests\AI\Logs_Notes\night-run.log; results to <root>\Tests\AI\night-results.txt:
#   build   cargo build --release (the CANDIDATE: all source changes since the baseline exe) -> bin\vicecity-x.exe. bin\vicecity.exe (the
#           BASELINE the user's caches belong to) is never overwritten by this script.
#   warm    -Warmup (every pipeline for the card, then the game exits by itself: "pipelines: preload done, leaving") for the baseline
#           and the candidate, on both cards. Caches are keyed to the translator build, so the two do not disturb each other.
#   tests   tools\run-test.ps1, one game at a time (about 3 minutes each, same route): baseline x2 and candidate x2 per card, then one
#           run per card for each switch on the candidate (-Detail Potato; the title-streaming limits).
#   report  a table of median ms per run and the differences.
# It stops only the processes named vicecity, vicecity-x, vicecity-diag. It keeps the PC and the display awake while it runs.
# Never pushes to git, never deletes a repo, never deploys: the result decides in the morning (or the next AI session) what is copied
# over bin\vicecity.exe (keep bin\vicecity-baseline.exe).
#   night-run.ps1                run everything
#   night-run.ps1 -Phase build|warm|tests|report   run one phase (tests and warm need the candidate built)
#   night-run.ps1 -DryRun        print the plan and the preflight, run nothing
param([ValidateSet('all', 'build', 'warm', 'tests', 'report')][string]$Phase = 'all', [switch]$DryRun, [int]$WarmMinutes = 80)
$ErrorActionPreference = 'Continue'
$program = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $program
$bin = Join-Path $program 'bin'
$baseline = Join-Path $bin 'vicecity.exe'
$baselineCopy = Join-Path $bin 'vicecity-baseline.exe'
$cand = Join-Path $bin 'vicecity-x.exe'
$logDir = Join-Path $root 'Tests\AI\Logs_Notes'; New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir 'night-run.log'
$results = Join-Path $root 'Tests\AI\night-results.txt'
function Log([string]$m) { $line = '{0}  {1}' -f (Get-Date -Format 'MM-dd HH:mm:ss'), $m; Add-Content $log $line; $line }
function Games { Get-Process vicecity, vicecity-x, vicecity-diag -ErrorAction SilentlyContinue }
function Stop-Games { Games | Stop-Process -Force -ErrorAction SilentlyContinue; Start-Sleep 3 }

# keep the PC and the display awake while this runs (process-scoped; ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED)
Add-Type -Namespace Win -Name Power -MemberDefinition '[System.Runtime.InteropServices.DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint f);' -ErrorAction SilentlyContinue
[void][Win.Power]::SetThreadExecutionState([uint32]2147483651)      # 0x80000003

$runs = @(
    @{ Name = 'v1-3050-a'; Gpu = 0; Extra = '' }, @{ Name = 'v1-3050-b'; Gpu = 0; Extra = '' },
    @{ Name = 'v1-1650-a'; Gpu = 1; Extra = '' }, @{ Name = 'v1-1650-b'; Gpu = 1; Extra = '' },
    @{ Name = 'cand-3050-a'; Gpu = 0; Extra = "-Exe `"$cand`"" }, @{ Name = 'cand-3050-b'; Gpu = 0; Extra = "-Exe `"$cand`"" },
    @{ Name = 'cand-1650-a'; Gpu = 1; Extra = "-Exe `"$cand`"" }, @{ Name = 'cand-1650-b'; Gpu = 1; Extra = "-Exe `"$cand`"" },
    @{ Name = 'potato-3050'; Gpu = 0; Extra = "-Exe `"$cand`" -Detail Potato" }, @{ Name = 'potato-1650'; Gpu = 1; Extra = "-Exe `"$cand`" -Detail Potato" },
    @{ Name = 'stream-3050'; Gpu = 0; Extra = "-Exe `"$cand`" -Set `"VICECITY_TITLE_STREAM_RING=32;VICECITY_TITLE_TEX_JOB_CAPS=2`"" },
    @{ Name = 'stream-1650'; Gpu = 1; Extra = "-Exe `"$cand`" -Set `"VICECITY_TITLE_STREAM_RING=32;VICECITY_TITLE_TEX_JOB_CAPS=2`"" }
)

function Preflight {
    $ok = $true
    Log "preflight: root $root"
    if (-not (Test-Path $baseline)) { Log 'FAIL no bin\vicecity.exe'; $ok = $false } else { Log ('baseline exe: ' + (Get-Item $baseline).LastWriteTime + ' ' + [math]::Round((Get-Item $baseline).Length / 1MB, 1) + ' MB') }
    if (Games) { Log 'FAIL a game process is already running'; $ok = $false }
    $free = [math]::Round((New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($program))).AvailableFreeSpace / 1GB, 1); Log "free space: $free GB"; if ($free -lt 30) { Log 'FAIL under 30 GB free'; $ok = $false }
    $chk = (& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $program 'launcher\check-game.ps1') -Check 2>&1 | ForEach-Object { "$_" }) -join ' '; Log "game folder: $chk"
    if ($chk -notmatch 'all \d+ game files are in place') { Log 'FAIL the game folder check is not clean'; $ok = $false }
    foreach ($t in 'ffmpeg') { if (-not (Get-Command $t -ErrorAction SilentlyContinue)) { Log "WARN no $t on PATH: run-test records no video (sheet.png missing)" } }
    return $ok
}

if ($DryRun) {
    'PLAN: build -> warm (baseline 1650, baseline 3050, candidate 1650, candidate 3050) -> tests (' + $runs.Count + ' runs) -> report'
    $runs | ForEach-Object { '  run-test.ps1 -Name {0} -Gpu {1} -Extra [{2}]' -f $_.Name, $_.Gpu, $_.Extra }
    'preflight: ' + $(if (Preflight) { 'OK' } else { 'NOT OK' }); return
}
Log "=== night run start (phase $Phase) ==="
if (-not (Preflight)) { Log 'preflight failed: nothing was run'; exit 1 }

if ($Phase -in 'all', 'build') {
    Log 'BUILD: cargo build --release -p vicecity --features "hwrt subrender"'
    if (-not (Test-Path $baselineCopy)) { Copy-Item $baseline $baselineCopy; Log "baseline copied to $baselineCopy" }
    Push-Location (Join-Path $program 'source')
    $t0 = Get-Date
    & cargo build --release -p vicecity --features "hwrt subrender" 2>&1 | Select-Object -Last 6 | ForEach-Object { Log ("  cargo: $_") }
    $code = $LASTEXITCODE
    Pop-Location
    $built = Join-Path $program 'source\target\release\vicecity.exe'
    if ($code -ne 0 -or -not (Test-Path $built)) { Log "BUILD FAILED (exit $code): stopping"; exit 2 }
    Copy-Item $built $cand -Force
    # the replacement shaders the candidate was built with sit beside it as for the baseline: bin\shader-replace is shared, left as it is
    Log ("BUILD OK in {0:N1} min: candidate {1} ({2} MB, {3})" -f ((Get-Date) - $t0).TotalMinutes, $cand, [math]::Round((Get-Item $cand).Length / 1MB, 1), (Get-FileHash $cand -Algorithm SHA256).Hash.Substring(0, 12))
}

function Warm([string]$label, [int]$adapter, [string]$exe) {
    if ($exe -and -not (Test-Path $exe)) { Log "WARM $label skipped: no $exe"; return $false }
    Stop-Games
    $playLog = Join-Path $program 'logs\play.log'
    $args = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $program 'launcher\start-game.ps1')`" -SeriesS -AdapterIndex $adapter -Warmup" + $(if ($exe) { " -Exe `"$exe`"" })
    Log "WARM $label (adapter $adapter): $args"
    $t0 = Get-Date
    $p = Start-Process powershell.exe -ArgumentList $args -WindowStyle Hidden -PassThru
    $done = $p.WaitForExit($WarmMinutes * 60 * 1000)
    if (-not $done) { Log "WARM $label TIMEOUT after $WarmMinutes min: stopping the game"; Stop-Games; try { $p.Kill() } catch {} }
    Stop-Games
    $okLog = (Test-Path $playLog) -and [bool](Select-String $playLog -Pattern 'preload done, leaving' -Quiet)
    Log ("WARM $label {0} in {1:N1} min (preload-done line in play.log: {2})" -f $(if ($done -and $okLog) { 'OK' } else { 'NOT CONFIRMED' }), ((Get-Date) - $t0).TotalMinutes, $okLog)
    if (Test-Path $playLog) { Copy-Item $playLog (Join-Path $logDir ("warm-$label.log")) -Force }
    return ($done -and $okLog)
}
if ($Phase -in 'all', 'warm') {
    $w = @{}
    $w['baseline-1650'] = Warm 'baseline-1650' 1 ''
    $w['baseline-3050'] = Warm 'baseline-3050' 0 ''
    $w['cand-1650'] = Warm 'cand-1650' 1 $cand
    $w['cand-3050'] = Warm 'cand-3050' 0 $cand
    Log ('warm summary: ' + (($w.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' '))
}

if ($Phase -in 'all', 'tests') {
    "name`tgpu`tworld_s`talive`tmedian_ms`trefusals`tnotes" | Set-Content $results -Encoding UTF8
    foreach ($run in $runs) {
        if ($run.Extra -match 'vicecity-x' -and -not (Test-Path $cand)) { Log "TEST $($run.Name) skipped: no candidate exe"; continue }
        $parsed = $null
        for ($try = 1; $try -le 2 -and -not ($parsed -and $parsed.valid); $try++) {
            Stop-Games; Start-Sleep 5
            Log "TEST $($run.Name) (gpu $($run.Gpu), try $try): $($run.Extra)"
            # run-test.ps1 in a HIDDEN child with its output in files: no visible console window, and no lost empty argument
            # (an empty -Extra '' vanishes through powershell -File: the argument is only passed when there is one)
            $outFile = Join-Path $env:TEMP ('nr-out-' + $run.Name + '.txt'); $errFile = Join-Path $env:TEMP ('nr-err-' + $run.Name + '.txt')
            $childArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $PSScriptRoot 'run-test.ps1')`" -Name $($run.Name) -Gpu $($run.Gpu)"
            if ($run.Extra) { $childArgs += ' -Extra "' + ($run.Extra -replace '"', '\"') + '"' }
            $child = Start-Process powershell.exe -ArgumentList $childArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
            if (-not $child.WaitForExit(12 * 60 * 1000)) { Log "TEST $($run.Name) TIMEOUT after 12 min: stopping it"; Stop-Games; try { $child.Kill() } catch {} }
            $lines = @(Get-Content $outFile -ErrorAction SilentlyContinue) + @(Get-Content $errFile -ErrorAction SilentlyContinue)
            $lines | ForEach-Object { Add-Content $log ("    $_") }
            $head = $lines | Where-Object { $_ -match 'world@(\d+)s alive=(\w+)' } | Select-Object -First 1
            $med = $lines | Where-Object { $_ -match '^median ms ([\d.]+)' } | Select-Object -First 1
            $ref = $lines | Where-Object { $_ -match 'refusals/60s (\d+)' } | Select-Object -First 1
            $bad = ($lines | Where-Object { $_ -match 'unhandled exception|panicked|device removed|out of memory' }) -join ' | '
            $world = if ($head -match 'world@(\d+)s') { [int]$Matches[1] } else { 0 }
            $alive = if ($head -match 'alive=(\w+)') { $Matches[1] } else { 'False' }
            $ms = if ($med -match '^median ms ([\d.]+)') { [double]$Matches[1] } else { $null }
            $rf = if ($ref -match 'refusals/60s (\d+)') { $Matches[1] } else { '' }
            $parsed = [pscustomobject]@{ valid = ($world -gt 0 -and $null -ne $ms); world = $world; alive = $alive; ms = $ms; ref = $rf; bad = $bad }
            Log ("  -> world@{0}s alive={1} median={2} refusals={3} {4}" -f $parsed.world, $parsed.alive, $parsed.ms, $parsed.ref, $(if ($bad) { "PROBLEM: $bad" }))
        }
        "{0}`t{1}`t{2}`t{3}`t{4}`t{5}`t{6}" -f $run.Name, $run.Gpu, $parsed.world, $parsed.alive, $parsed.ms, $parsed.ref, $(if ($parsed.valid) { '' } else { 'INVALID (world never drew or no frame lines: is the desktop locked?)' }) + $parsed.bad | Add-Content $results -Encoding UTF8
        Stop-Games
    }
}

if ($Phase -in 'all', 'report') {
    if (Test-Path $results) {
        $rows = Import-Csv $results -Delimiter "`t"
        function Best($prefix) { $v = @($rows | Where-Object { $_.name -like "$prefix*" -and $_.median_ms } | ForEach-Object { [double]$_.median_ms }); if ($v.Count) { ($v | Measure-Object -Minimum).Minimum } else { $null } }
        Log '=== REPORT (best median ms of the runs; lower is better) ==='
        foreach ($card in '3050', '1650') {
            $b = Best "v1-$card"; $c = Best "cand-$card"; $po = Best "potato-$card"; $st = Best "stream-$card"
            $d = { param($x, $ref) if ($null -ne $x -and $null -ne $ref) { '{0:N1} ms ({1:+0.0;-0.0} vs candidate)' -f $x, ($x - $ref) } else { 'no result' } }
            Log ("{0}: baseline {1}; candidate {2}{3}; potato {4}; stream limits {5}" -f $card, $(if ($null -ne $b) { '{0:N1} ms' -f $b } else { 'no result' }),
                $(if ($null -ne $c) { '{0:N1} ms' -f $c } else { 'no result' }), $(if ($null -ne $b -and $null -ne $c) { ' (' + ('{0:+0.0;-0.0}' -f ($c - $b)) + ' vs baseline)' }), (& $d $po $c), (& $d $st $c))
        }
    }
    Log "results table: $results"
}
Log '=== night run finished ==='
