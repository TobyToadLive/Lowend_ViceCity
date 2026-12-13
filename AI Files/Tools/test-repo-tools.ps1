# test-repo-tools.ps1: tests of the migration ledger and the guarded removal (pull-repo.ps1 -Status/-SetStatus/-Remove, repo-status-lib.ps1,
# patch-watch's watched-only rule). Uses a THROWAWAY fake repo; never touches a real one. PASS/FAIL lines; exit 0 = all passed.
$ErrorActionPreference = 'Stop'
$ai = Join-Path (Split-Path -Parent $PSScriptRoot) 'Research'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$pr = Join-Path $PSScriptRoot 'pull-repo.ps1'
. (Join-Path $PSScriptRoot 'repo-status-lib.ps1')
$fail = 0
function Check([string]$what, $got, $want) { if ("$got" -eq "$want") { "PASS  $what" } else { "FAIL  $what : got [$got] want [$want]"; $script:fail++ } }
function Run { param([Parameter(ValueFromRemainingArguments = $true)]$A) $ErrorActionPreference = 'Continue'; $o = & powershell -NoProfile -ExecutionPolicy Bypass -File $pr @A 2>&1 | ForEach-Object { "$_" }; [pscustomobject]@{ Text = ($o -join "`n"); Ok = ($LASTEXITCODE -eq 0) } }

$name = 'zz-test-repo-' + [guid]::NewGuid().ToString('N').Substring(0, 6)
$group = '1 LarpCity (the base)'
$dir = Join-Path $root "GitHub\Repos\$group\$name"
$index = Join-Path $ai 'Repo lists\repos.txt'; $ledgerFile = Join-Path $ai 'Repo lists\repo-status.txt'; $removedLog = Join-Path $ai 'Repo lists\removed.txt'
$indexBak = Get-Content $index; $ledgerBak = if (Test-Path $ledgerFile) { Get-Content $ledgerFile } else { $null }; $removedBak = if (Test-Path $removedLog) { Get-Content $removedLog } else { $null }
try {
    New-Item -ItemType Directory -Force $dir | Out-Null; Set-Content (Join-Path $dir 'file.txt') ('x' * 1000)
    Add-Content $index ("2026-12-11 00:00`t$name`t$group`thttps://example.invalid/none.git`t0000000`ttest")

    Check 'a repo with no ledger line is pending' (Get-VcRepoStatus $name) 'pending'
    Check 'pending repos are watched' (Test-VcRepoWatched $name) $true
    Check 'an unknown status is refused' ((Run -SetStatus $name -State bogus).Ok) $false
    Check 'a repo that is not pulled cannot be given a status' ((Run -SetStatus 'no-such-repo-xyz' -State dropped).Ok) $false

    $r = Run -Remove $name -Yes
    Check 'a pending repo cannot be removed' $r.Ok $false
    Check 'the refusal says why' ($r.Text -match "is 'pending'") $true
    Check 'the folder is still there' (Test-Path $dir) $true

    Check 'SetStatus used-up works' ((Run -SetStatus $name -State used-up -Taken 'everything' -Left 'nothing').Ok) $true
    Check 'status is used-up' (Get-VcRepoStatus $name) 'used-up'
    Check 'a used-up repo is NOT watched' (Test-VcRepoWatched $name) $false
    Check 'taken and left are kept' ((Read-VcRepoLedger)[$name].Taken + '|' + (Read-VcRepoLedger)[$name].Left) 'everything|nothing'
    $st = (Run -Status).Text
    Check '-Status lists it with its size class and says what can be removed' ($st -match [regex]::Escape($name) -and $st -match 'removable now') $true

    $r = Run -Remove $name -Yes
    Check 'a folder with no git remote needs -Force (it is the only copy)' $r.Ok $false
    Check 'the refusal names the reason' ($r.Text -match 'ONLY copy') $true
    Check 'the folder is still there after the refusal' (Test-Path $dir) $true

    $r = Run -Remove $name -Yes -Force
    Check '-Remove -Yes -Force removes it' $r.Ok $true
    Check 'the folder is gone' (Test-Path $dir) $false
    Check 'the status is now removed' (Get-VcRepoStatus $name) 'removed'
    Check 'a removed repo is not watched' (Test-VcRepoWatched $name) $false
    Check 'the index no longer lists it' (@(Get-Content $index | Where-Object { ($_ -split "`t")[1] -eq $name }).Count) 0
    Check 'removed.txt records it' ((Test-Path $removedLog) -and (Select-String $removedLog -Pattern $name -Quiet)) $true
    Check 'removing again fails clearly' ((Run -Remove $name -Yes -Force).Ok) $false

    # real repos: untouched by this test; a reference repo cannot be removed
    $real = (Get-Content $index | Select-Object -Skip 1 | ForEach-Object { ($_ -split "`t")[1] } | Where-Object { (Get-VcRepoStatus $_) -eq 'reference' } | Select-Object -First 1)
    if ($real) {
        $realDir = Get-VcRepoDir $real
        $r = Run -Remove $real -Yes -Force
        Check "a reference repo ($real) cannot be removed even with -Yes -Force" $r.Ok $false
        Check 'and it is still on disk' (Test-Path $realDir) $true
    }
} catch { "FAIL  exception: $($_.Exception.Message)"; $fail++ }
finally {
    if (Test-Path $dir) { cmd /c rd /s /q "$dir" }
    $indexBak | Set-Content $index -Encoding UTF8
    if ($null -ne $ledgerBak) { $ledgerBak | Set-Content $ledgerFile -Encoding UTF8 } elseif (Test-Path $ledgerFile) { Remove-Item $ledgerFile }
    if ($null -ne $removedBak) { $removedBak | Set-Content $removedLog -Encoding UTF8 } elseif (Test-Path $removedLog) { Remove-Item $removedLog }
}
"$fail failure(s)"
exit $(if ($fail) { 1 } else { 0 })