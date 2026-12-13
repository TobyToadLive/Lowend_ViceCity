# test-update.ps1: tests of launcher\vc-update.ps1 against REAL temporary git repositories (a bare "origin" and two clones). No network.
#   powershell -File tools\test-update.ps1       prints PASS/FAIL lines and "<n> failure(s)"
# config\vicecity.ini is saved and put back (the update flags are written there).
$ErrorActionPreference = 'Continue'   # native git writes warnings to stderr; failures are checked by exit code
$here = Split-Path -Parent $PSScriptRoot
. (Join-Path $here 'launcher\vc-config.ps1')
. (Join-Path $here 'launcher\vc-update.ps1')
$fail = 0
function Check([string]$Name, $Got, $Want) { if ("$Got" -eq "$Want") { "PASS  $Name" } else { "FAIL  $Name : got [$Got] want [$Want]"; $script:fail++ } }
if (-not (Find-VcGit)) { 'SKIP  git is not installed'; '0 failure(s)'; exit 0 }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('vc-update-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $tmp | Out-Null
$env:GIT_TERMINAL_PROMPT = '0'
function G([string]$Repo, [string[]]$A) { $o = & git -C $Repo -c user.name=test -c user.email=test@example.invalid -c core.autocrlf=false @A 2>&1; if ($LASTEXITCODE -ne 0) { throw "git $($A -join ' ') failed: $o" } }
$ini = $script:VcIni; $had = Test-Path $ini; $bak = if ($had) { Get-Content $ini } else { $null }
try {
    $origin = Join-Path $tmp 'origin.git'; $a = Join-Path $tmp 'A'; $b = Join-Path $tmp 'B'
    & git init -q --bare -b main $origin 2>&1 | Out-Null
    & git clone -q $origin $a 2>&1 | Out-Null; & git clone -q $origin $b 2>&1 | Out-Null
    New-Item -ItemType Directory -Force (Join-Path $a 'Runtime') | Out-Null
    'one' | Set-Content (Join-Path $a 'Runtime\file.txt'); G $a @('add', '-A'); G $a @('commit', '-q', '-m', 'first'); G $a @('push', '-q', '-u', 'origin', 'HEAD:main')
    G $b @('pull', '-q', 'origin', 'main'); G $b @('branch', '-q', '--set-upstream-to=origin/main')

    $noRepo = Join-Path $tmp 'plain'; New-Item -ItemType Directory $noRepo | Out-Null
    Check 'a folder that is not a repository says so (no crash)' (Get-VcUpdateStatus $noRepo).State 'NotARepo'
    Check 'just cloned: up to date' (Get-VcUpdateStatus $a).State 'UpToDate'

    'two' | Set-Content (Join-Path $b 'Runtime\file.txt'); G $b @('add', '-A'); G $b @('commit', '-q', '-m', 'second'); G $b @('push', '-q', 'origin', 'HEAD:main')
    $s = Get-VcUpdateStatus $a
    Check 'a newer commit in the repository: Behind 1 with a message' "$($s.State)|$($s.Behind)|$($s.Message -match 'update is available')" 'Behind|1|True'

    $u = Install-VcUpdate $a
    Check 'Install-VcUpdate pulls it and lists the changed file' "$($u.Ok)|$($u.Changed -contains 'Runtime/file.txt')|$((Get-Content (Join-Path $a 'Runtime\file.txt')))" 'True|True|two'
    Check 'after the update the copy is up to date' (Get-VcUpdateStatus $a).State 'UpToDate'
    Check 'a doc-only update does not ask for a rebuild' $u.NeedsBuild $false
    Check 'the update flag for the graphics cache was set' (Get-VcConfig)['update_cache_check'] 'yes'

    Check 'program code in the update asks for a rebuild' (Set-VcUpdateFlags @('Runtime/source/crates/vicecity-gpu/src/x.rs')) $true
    Check 'and sets update_needs_build' (Get-VcConfig)['update_needs_build'] 'yes'
    Check 'a README-only change does not' (Set-VcUpdateFlags @('README.txt')) $false

    # a hand-edited file that the update would overwrite: refused, nothing lost
    'three' | Set-Content (Join-Path $b 'Runtime\file.txt'); G $b @('add', '-A'); G $b @('commit', '-q', '-m', 'third'); G $b @('push', '-q', 'origin', 'HEAD:main')
    'my own edit' | Set-Content (Join-Path $a 'Runtime\file.txt')
    $u = Install-VcUpdate $a
    Check 'an update that would overwrite hand edits is refused with a reason' "$($u.Ok)|$($u.Message -match 'changed by hand')|$((Get-Content (Join-Path $a 'Runtime\file.txt')))" 'False|True|my own edit'
    G $a @('checkout', '-q', '--', 'Runtime/file.txt')

    # no repository address / unreachable address / not signed in
    $c = Join-Path $tmp 'C'; & git init -q -b main $c 2>&1 | Out-Null
    Check 'no origin: NoRemote' (Get-VcUpdateStatus $c).State 'NoRemote'
    G $c @('remote', 'add', 'origin', 'https://127.0.0.1:9/nothing.git')
    $sw = [Diagnostics.Stopwatch]::StartNew(); $s = Get-VcUpdateStatus $c; $sw.Stop()
    Check 'unreachable address: Offline, and it answers fast (under 40 s, no prompt)' "$($s.State)|$($sw.Elapsed.TotalSeconds -lt 40)" 'Offline|True'
    Check 'the Offline message says nothing was checked' ($s.Message -match 'not checked') $true
    # Invoke-VcGit never asks: a command that would wait is cut off
    $t = Invoke-VcGit $a @('fetch', 'https://127.0.0.1:9/x.git') 15000
    Check 'a failing git call returns an exit code instead of hanging' ($t.Exit -ne 0) $true
} finally {
    if ($had) { $bak | Set-Content $ini -Encoding UTF8 } elseif (Test-Path $ini) { Remove-Item $ini }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
"$fail failure(s)"
if ($fail) { exit 1 }
