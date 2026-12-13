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

    # ---- RELEASE MODE: a copy from the installer or the portable zip (no .git, Runtime\version.txt) updates from the Releases page ----
    $inst = Join-Path $tmp 'installed'
    foreach ($d in 'Runtime\bin', 'Runtime\Data', 'Runtime\config', 'Runtime\logs', 'Game') { New-Item -ItemType Directory -Force (Join-Path $inst $d) | Out-Null }
    '1.0.0' | Set-Content (Join-Path $inst 'Runtime\version.txt'); 'old' | Set-Content (Join-Path $inst 'Runtime\bin\vicecity.exe'); 'oldlauncher' | Set-Content (Join-Path $inst 'ViceCity.exe')
    'mine' | Set-Content (Join-Path $inst 'Runtime\Data\profiles.json'); 'cfg' | Set-Content (Join-Path $inst 'Runtime\config\vicecity.ini'); 'game' | Set-Content (Join-Path $inst 'Game\file.bin')
    $new = Join-Path $tmp 'newtree'
    foreach ($d in 'Runtime\bin', 'Runtime\launcher', 'Runtime\config') { New-Item -ItemType Directory -Force (Join-Path $new $d) | Out-Null }
    '1.1.0' | Set-Content (Join-Path $new 'Runtime\version.txt'); 'new' | Set-Content (Join-Path $new 'Runtime\bin\vicecity.exe'); 'newlauncher' | Set-Content (Join-Path $new 'ViceCity.exe'); 'x' | Set-Content (Join-Path $new 'Runtime\launcher\added.txt')
    'shipped-config' | Set-Content (Join-Path $new 'Runtime\config\vicecity.ini')
    $relDir = Join-Path $tmp 'releases'; New-Item -ItemType Directory -Force $relDir | Out-Null
    $zip = Join-Path $relDir 'ViceCity-Portable-1.1.0.zip'; Compress-Archive -Path (Join-Path $new '*') -DestinationPath $zip
    $hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
    ($hash + '  ViceCity-Portable-1.1.0.zip') | Set-Content (Join-Path $relDir 'SHA256SUMS.txt') -Encoding ascii
    function Uri-Of([string]$p) { ([Uri]$p).AbsoluteUri }
    $json = @(
        @{ tag_name = 'v2.0.0'; draft = $true; assets = @() },
        @{ tag_name = 'v1.1.0'; draft = $false; assets = @(@{ name = 'ViceCity-Portable-1.1.0.zip'; browser_download_url = (Uri-Of $zip) }, @{ name = 'SHA256SUMS.txt'; browser_download_url = (Uri-Of (Join-Path $relDir 'SHA256SUMS.txt')) }) },
        @{ tag_name = 'v1.0.0'; draft = $false; assets = @() }
    ) | ConvertTo-Json -Depth 6
    $jsonFile = Join-Path $relDir 'releases.json'; $json | Set-Content $jsonFile -Encoding UTF8
    $env:VICECITY_RELEASES_URL = Uri-Of $jsonFile
    Check 'release mode: a newer release is found (a draft is ignored)' (Get-VcUpdateStatus $inst).State 'Behind'
    $s = Get-VcUpdateStatus $inst
    Check 'release mode: it names the versions' "$($s.Latest)|$($s.Current)|$($s.Message -match '1\.1\.0')" '1.1.0|1.0.0|True'
    '1.1.0' | Set-Content (Join-Path $inst 'Runtime\version.txt')
    Check 'release mode: the newest version is up to date' (Get-VcUpdateStatus $inst).State 'UpToDate'
    '1.0.0' | Set-Content (Join-Path $inst 'Runtime\version.txt')
    Check 'a version tag is read with or without the v' "$(ConvertTo-VcVersion 'v1.2')|$(ConvertTo-VcVersion '2026.12.13')|$(ConvertTo-VcVersion 'nonsense')" '1.2|2026.12.13|'
    $u = Install-VcReleaseUpdate $inst -NoApply
    Check 'release mode: the zip is downloaded, checked and unpacked' "$($u.Ok)|$(Test-Path (Join-Path $u.Stage 'Runtime\bin\vicecity.exe'))" 'True|True'
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'launcher\update-apply.ps1') -Stage $u.Stage -Target $inst -NoRelaunch -Cleanup $u.Tmp | Out-Null
    Check 'applied: the new program and launcher are in place' "$((Get-Content (Join-Path $inst 'Runtime\bin\vicecity.exe')))|$((Get-Content (Join-Path $inst 'ViceCity.exe')))|$(Test-Path (Join-Path $inst 'Runtime\launcher\added.txt'))" 'new|newlauncher|True'
    Check 'applied: version.txt is the new version' ((Get-Content (Join-Path $inst 'Runtime\version.txt')) | Select-Object -First 1) '1.1.0'
    Check 'applied: profiles, the settings file and the game stay untouched' "$((Get-Content (Join-Path $inst 'Runtime\Data\profiles.json')))|$((Get-Content (Join-Path $inst 'Runtime\config\vicecity.ini')))|$((Get-Content (Join-Path $inst 'Game\file.bin')))" 'mine|cfg|game'
    Check 'applied: the staging folder was cleaned up' (Test-Path $u.Tmp) $false
    Check 'applied: update.log says so' ((Get-Content (Join-Path $inst 'Runtime\logs\update.log') -Raw) -match 'update copied') $true
    '1.0.0' | Set-Content (Join-Path $inst 'Runtime\version.txt'); 'old' | Set-Content (Join-Path $inst 'Runtime\bin\vicecity.exe')
    ('0' * 64 + '  ViceCity-Portable-1.1.0.zip') | Set-Content (Join-Path $relDir 'SHA256SUMS.txt') -Encoding ascii
    $bad = Install-VcReleaseUpdate $inst -NoApply
    Check 'a download that does not match its checksum is refused and nothing changes' "$($bad.Ok)|$($bad.Message -match 'checksum')|$((Get-Content (Join-Path $inst 'Runtime\bin\vicecity.exe')))" 'False|True|old'
    $env:VICECITY_RELEASES_URL = Uri-Of (Join-Path $relDir 'missing.json')
    Check 'release mode: an unreachable list is Offline, not a crash' (Get-VcUpdateStatus $inst).State 'Offline'
    # a release with NO SHA256SUMS.txt: the checksum GitHub records for the asset (its digest) is used
    $json2 = @(@{ tag_name = 'v1.1.0'; draft = $false; assets = @(@{ name = 'ViceCity-Portable-1.1.0.zip'; browser_download_url = (Uri-Of $zip); digest = ('sha256:' + $hash) }) }) | ConvertTo-Json -Depth 6
    $json2File = Join-Path $relDir 'releases-digest.json'; $json2 | Set-Content $json2File -Encoding UTF8
    $env:VICECITY_RELEASES_URL = Uri-Of $json2File
    $okd = Install-VcReleaseUpdate $inst -NoApply
    Check 'a release without SHA256SUMS.txt is checked against the asset digest' "$($okd.Ok)|$(Test-Path (Join-Path $okd.Stage 'Runtime\bin\vicecity.exe'))" 'True|True'
    if ($okd.Tmp) { Remove-Item $okd.Tmp -Recurse -Force -ErrorAction SilentlyContinue }
    $json3 = @(@{ tag_name = 'v1.1.0'; draft = $false; assets = @(@{ name = 'ViceCity-Portable-1.1.0.zip'; browser_download_url = (Uri-Of $zip); digest = ('sha256:' + ('1' * 64)) }) }) | ConvertTo-Json -Depth 6
    $json3File = Join-Path $relDir 'releases-baddigest.json'; $json3 | Set-Content $json3File -Encoding UTF8
    $env:VICECITY_RELEASES_URL = Uri-Of $json3File
    $badd = Install-VcReleaseUpdate $inst -NoApply
    Check 'a wrong asset digest is refused' "$($badd.Ok)|$($badd.Message -match 'checksum')" 'False|True'
    $json4 = @(@{ tag_name = 'v1.1.0'; draft = $false; assets = @(@{ name = 'ViceCity-Portable-1.1.0.zip'; browser_download_url = (Uri-Of $zip) }) }) | ConvertTo-Json -Depth 6
    $json4File = Join-Path $relDir 'releases-nosum.json'; $json4 | Set-Content $json4File -Encoding UTF8
    $env:VICECITY_RELEASES_URL = Uri-Of $json4File
    $nos = Install-VcReleaseUpdate $inst -NoApply
    Check 'no digest and no SHA256SUMS.txt: refused (never installs an unchecked download)' "$($nos.Ok)" 'False'    Remove-Item Env:VICECITY_RELEASES_URL
    # the launcher (ViceCity.exe in the install folder) is NOT the game; the game (vicecity.exe in a bin folder) is
    $fake = Join-Path $tmp 'fake'; New-Item -ItemType Directory -Force (Join-Path $fake 'Runtime\bin') | Out-Null
    Copy-Item "$env:WINDIR\System32\ping.exe" (Join-Path $fake 'ViceCity.exe') -Force; Copy-Item "$env:WINDIR\System32\ping.exe" (Join-Path $fake 'Runtime\bin\vicecity.exe') -Force
    $pl = Start-Process (Join-Path $fake 'ViceCity.exe') -ArgumentList '-n', '40', '127.0.0.1' -PassThru -WindowStyle Hidden
    Start-Sleep 1
    $other = @(Get-VcGameProcess | Where-Object { $_.Id -eq $pl.Id }).Count
    Check 'the launcher process (ViceCity.exe) is not taken for the running game' $other 0
    $pg = Start-Process (Join-Path $fake 'Runtime\bin\vicecity.exe') -ArgumentList '-n', '40', '127.0.0.1' -PassThru -WindowStyle Hidden
    Start-Sleep 1
    Check 'the game process (vicecity.exe in bin) is found' (@(Get-VcGameProcess | Where-Object { $_.Id -eq $pg.Id }).Count) 1
    Check 'a game from ANOTHER install folder does not count when a root is given' (@(Get-VcGameProcess (Join-Path $tmp 'elsewhere') | Where-Object { $_.Id -eq $pg.Id }).Count) 0
    Check 'a game from THIS install folder counts when its root is given' (@(Get-VcGameProcess $fake | Where-Object { $_.Id -eq $pg.Id }).Count) 1
    Stop-Process -Id $pl.Id, $pg.Id -Force -ErrorAction SilentlyContinue
    # update-apply.ps1 waits for the launcher stub (ViceCity.exe of the target) before it copies over it
    $st = Join-Path $tmp 'stub'; New-Item -ItemType Directory -Force (Join-Path $st 'target\Runtime\logs'), (Join-Path $st 'stage') | Out-Null
    Copy-Item "$env:WINDIR\System32\ping.exe" (Join-Path $st 'target\ViceCity.exe'); 'new' | Set-Content (Join-Path $st 'stage\ViceCity.exe')
    $stubProc = Start-Process (Join-Path $st 'target\ViceCity.exe') -ArgumentList '-n', '6', '127.0.0.1' -PassThru -WindowStyle Hidden; Start-Sleep 1
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'launcher\update-apply.ps1') -Stage (Join-Path $st 'stage') -Target (Join-Path $st 'target') -NoRelaunch | Out-Null
    Check 'update-apply waits for the running launcher stub, then replaces ViceCity.exe' "$($stubProc.HasExited)|$((Get-Content (Join-Path $st 'target\ViceCity.exe') | Select-Object -First 1))" 'True|new'
} finally {
    if ($had) { $bak | Set-Content $ini -Encoding UTF8 } elseif (Test-Path $ini) { Remove-Item $ini }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
"$fail failure(s)"
if ($fail) { exit 1 }
