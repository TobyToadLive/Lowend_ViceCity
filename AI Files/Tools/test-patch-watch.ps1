# test-patch-watch.ps1: end-to-end test of the morning watch (patch-watch.ps1) in a THROWAWAY workspace: nothing real is touched.
# It builds a temp workspace (copies of the scripts, a repos.txt, a fake program tree) and a local git "remote", then checks:
#   1. a watched repo that is not on disk is cloned shallowly (BOOTSTRAP) and produces no patch
#   2. a new upstream commit becomes a saved patch AND a port map (which upstream files have a counterpart in OUR tree)
#   3. the ledger line, the review command, and that a dropped repo is not watched
# PASS/FAIL lines; exit 0 = all passed.
$ErrorActionPreference = 'Stop'
$fail = 0
function Check([string]$what, $got, $want) { if ("$got" -eq "$want") { "PASS  $what" } else { "FAIL  $what : got [$got] want [$want]"; $script:fail++ } }
$srcScripts = $PSScriptRoot
$ws = Join-Path $env:TEMP ('vc-pw-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$scripts = Join-Path $ws 'AI Files\Tools'; $ai = Join-Path $ws 'AI Files\Research'
$prog = Join-Path $ws 'Runtime\source'
$remote = Join-Path $env:TEMP ('vc-pw-remote-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$work = Join-Path $env:TEMP ('vc-pw-work-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
function G { $ErrorActionPreference = 'Continue'; & git -c user.name=test -c user.email=test@example.com @args 2>&1 | Out-Null }
try {
    New-Item -ItemType Directory -Force $scripts, "$ai\Repo lists", "$ai\Patches", "$prog\crates\vicecity-gpu\src", "$prog\apps\vicecity\src" | Out-Null
    Copy-Item "$srcScripts\patch-watch.ps1", "$srcScripts\repo-status-lib.ps1" $scripts
    Set-Content "$prog\crates\vicecity-gpu\src\mips.rs" '// ours'; Set-Content "$prog\apps\vicecity\src\main.rs" '// ours'
    # the fake upstream: a bare repo, a working clone with a first commit
    G init --bare -b main $remote
    G clone $remote $work
    New-Item -ItemType Directory -Force "$work\crates\larp-gpu\src", "$work\apps\larp\src", "$work\docs" | Out-Null
    Set-Content "$work\crates\larp-gpu\src\mips.rs" 'v1'; Set-Content "$work\apps\larp\src\main.rs" 'v1'; Set-Content "$work\docs\readme.md" 'v1'
    G -C $work add -A; G -C $work commit -m first; G -C $work push origin HEAD:main
    $url = 'file:///' + ($remote -replace '\\', '/')
    "date`tname`tgroup`turl`tcommit`twhy`n2026-12-12 00:00`tfake-upstream`t1 LarpCity (the base)`t$url`t0000000`ttest" | Set-Content "$ai\Repo lists\repos.txt" -Encoding UTF8
    $pw = Join-Path $scripts 'patch-watch.ps1'
    function Watch { param([Parameter(ValueFromRemainingArguments = $true)]$A) $ErrorActionPreference = 'Continue'; ((& powershell -NoProfile -ExecutionPolicy Bypass -File $pw @A 2>&1) | ForEach-Object { "$_" }) -join "`n" }

    # 1. bootstrap
    $o = Watch -Force
    Check 'a watched repo that is not on disk is cloned (BOOT line)' ($o -match 'BOOT\s+fake-upstream\s+cloned at') $true
    Check 'the clone exists' (Test-Path (Join-Path $ws 'GitHub\Repos\1 LarpCity (the base)\fake-upstream\.git')) $true
    Check 'the first run makes no patch (the tip is only the baseline)' ($o -match '0 with new patches') $true
    Check 'it counts the fresh clone' ($o -match '1 cloned fresh') $true

    # 2. a new upstream commit
    Set-Content "$work\crates\larp-gpu\src\mips.rs" 'v2'; Set-Content "$work\crates\larp-gpu\src\brand_new.rs" 'new'
    Set-Content "$work\apps\larp\src\main.rs" 'v2'; Set-Content "$work\docs\readme.md" 'v2'
    G -C $work add -A; G -C $work commit -m second; G -C $work push origin HEAD:main
    $o = Watch -Force
    Check 'the new commit is reported' ($o -match 'NEW\s+fake-upstream') $true
    Check 'the report says 2 files have a counterpart in ours, 1 is new here, 1 other' ($o -match '4 files: 2 have a counterpart in ours, 1 are new here, 1 other') $true
    $patch = Get-ChildItem "$ai\Patches" -Recurse -Filter 'fake-upstream.patch' | Select-Object -First 1
    $map = Get-ChildItem "$ai\Patches" -Recurse -Filter 'fake-upstream.map.txt' | Select-Object -First 1
    Check 'the patch file is saved' ([bool]$patch -and $patch.Length -gt 0) $true
    Check 'the map file is saved' ([bool]$map) $true
    $m = if ($map) { Get-Content $map.FullName } else { @() }
    Check 'map: crates/larp-gpu/src/mips.rs -> crates/vicecity-gpu/src/mips.rs (ours has it)' ([bool]($m -match "^ours-has-it`tcrates/larp-gpu/src/mips.rs`tcrates/vicecity-gpu/src/mips.rs$")) $true
    Check 'map: apps/larp/src/main.rs -> apps/vicecity/src/main.rs (ours has it)' ([bool]($m -match "^ours-has-it`tapps/larp/src/main.rs`tapps/vicecity/src/main.rs$")) $true
    Check 'map: a brand new upstream file is marked ours-missing' ([bool]($m -match "^ours-missing`tcrates/larp-gpu/src/brand_new.rs`tcrates/vicecity-gpu/src/brand_new.rs$")) $true
    Check 'map: docs are "other"' ([bool]($m -match "^other`tdocs/readme.md")) $true
    Check 'the clone was brought up to date' ((Get-Content (Join-Path $ws 'GitHub\Repos\1 LarpCity (the base)\fake-upstream\crates\larp-gpu\src\mips.rs')) -join '') 'v2'
    $led = Get-Content "$ai\Patches\patches.txt" | Select-Object -Skip 1
    Check 'the ledger has one pending line' (@($led | Where-Object { ($_ -split "`t")[1] -eq 'fake-upstream' -and ($_ -split "`t")[6] -eq 'pending' }).Count) 1
    Check 'a second check the same day with no new commit finds nothing' ((Watch -Force) -match '0 with new patches') $true

    # 3. review, and a dropped repo is not watched
    Check 'review keep is recorded' ((Watch -Review fake-upstream -Verdict keep -Note 'test') -match '1 pending patch') $true
    . (Join-Path $scripts 'repo-status-lib.ps1')
    Set-VcRepoStatus 'fake-upstream' 'dropped' 'n/a' 'test'
    Set-Content "$work\docs\readme.md" 'v3'; G -C $work add -A; G -C $work commit -m third; G -C $work push origin HEAD:main
    Check 'a dropped repo is not watched (0 checked)' ((Watch -Force) -match 'checked 0 repo') $true
} catch { "FAIL  exception: $($_.Exception.Message)"; $fail++ }
finally { foreach ($p in $ws, $remote, $work) { if (Test-Path $p) { cmd /c rd /s /q "$p" } } }
"$fail failure(s)"
exit $(if ($fail) { 1 } else { 0 })
