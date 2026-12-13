# make-release.ps1: builds the Windows release files for the END USER (never pushed to git; they go to GitHub's Releases page).
#   make-release.ps1                        tests first, then stage the tree and write the portable zip, the installer and the checksums
#   make-release.ps1 -Version 1.0.0         the version in the file names (default: today's date, yyyy.MM.dd)
#   make-release.ps1 -Build                 rebuild bin\vicecity.exe from the source first (cargo build --release, hwrt subrender)
#   make-release.ps1 -SkipTests             do not run the tests (for a quick re-pack of what was already tested)
#   make-release.ps1 -Out D:\Releases       where the files go (default <root>\GitHub\Releases, which stays on this PC)
# Output, in <Out>:
#   ViceCity-<version>\                     the staged tree (what the zip and the installer hold)
#   ViceCity-Portable-<version>.zip         unpack anywhere writable, double-click ViceCity.exe
#   ViceCity-Setup-<version>.exe            the installer (it holds the same tree; see installer\Setup.cs)
#   SHA256SUMS.txt
# The tree has the BUILT program (bin\vicecity.exe, the replacement shaders) and no source: launcher\install.ps1 and setup.ps1 see that
# and skip the build tools. NOT in it: the game, DLSS and FidelityFX DLLs (the vendors' own; setup.ps1 says where to get them),
# the Agility SDK (setup.ps1 fetches it), the author's config and saves, the old test builds, the source, chats.
param([string]$Version = '', [switch]$Build, [switch]$SkipTests, [string]$Out = '')
$ErrorActionPreference = 'Stop'
$tools = $PSScriptRoot
$program = Split-Path -Parent $tools                 # Runtime
$root = Split-Path -Parent $program                  # the workspace root
if (-not $Version) { $Version = Get-Date -Format 'yyyy.MM.dd' }
if (-not $Out) { $Out = Join-Path $root 'GitHub\Releases' }
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path

function Step([string]$s) { ''; "== $s" }
function Run-Tests {
    Step 'tests'
    Push-Location (Join-Path $program 'source')
    $ea = $ErrorActionPreference; $ErrorActionPreference = 'Continue'      # (cargo writes its warnings to stderr)
    $o = cargo test --workspace --quiet 2>&1
    $code = $LASTEXITCODE; $ErrorActionPreference = $ea; Pop-Location
    $groups = @($o | Select-String 'test result: ok').Count
    if ($code -ne 0) { $o | Select-String 'FAILED|panicked|^error' | Select-Object -First 8 | ForEach-Object { $_.Line }; throw 'cargo test failed' }
    "  cargo test --workspace: $groups groups ok"
    foreach ($t in 'test-launcher.ps1', 'check-mds.ps1') {
        $o = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $tools $t) 2>&1
        $last = ($o | Select-Object -Last 1)
        if ("$last" -notmatch '^0 failure') { $o | Select-Object -Last 8; throw "$t failed" }
        "  ${t}: $last"
    }
    $o = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $program 'launcher\wizard.ps1') -SelfTest 2>&1
    $last = ($o | Select-Object -Last 1)
    if ("$last" -notmatch '^0 failure') { $o | Select-Object -Last 8; throw 'the wizard self-test failed' }
    "  wizard self-test: $last"
}
if (-not $SkipTests) { Run-Tests } else { 'tests skipped (-SkipTests)' }

if ($Build) {
    Step 'build'
    Get-Process vicecity, vicecity-x, vicecity-diag -ErrorAction SilentlyContinue | Stop-Process -Force
    Push-Location (Join-Path $program 'source')
    $ea = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    cargo build --release -p vicecity --features "hwrt subrender" 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE; $ErrorActionPreference = $ea; Pop-Location
    if ($code -ne 0) { throw 'cargo build failed' }
    Copy-Item (Join-Path $program 'source\target\release\vicecity.exe') (Join-Path $program 'bin\vicecity.exe') -Force
    '  bin\vicecity.exe rebuilt'
}
foreach ($need in 'bin\vicecity.exe', 'bin\shader-replace', 'launcher\wizard.ps1') { if (-not (Test-Path (Join-Path $program $need))) { throw "missing Runtime\$need" } }
if (-not (Test-Path (Join-Path $root 'ViceCity.exe'))) { throw 'missing ViceCity.exe (tools\build-launcher-exe.ps1)' }

Step 'stage the tree'
$stage = Join-Path $Out "ViceCity-$Version"
if (Test-Path $stage) {
    if (-not ((Resolve-Path $stage).Path.StartsWith($Out + '\'))) { throw 'refusing to clear a folder outside the output folder' }
    Remove-Item $stage -Recurse -Force
}
New-Item -ItemType Directory -Force $stage | Out-Null
function Copy-Tree([string]$From, [string]$To, [string[]]$SkipNames = @()) {
    New-Item -ItemType Directory -Force $To | Out-Null
    Get-ChildItem $From -Force | Where-Object { $SkipNames -notcontains $_.Name } | ForEach-Object {
        if ($_.PSIsContainer) { Copy-Tree $_.FullName (Join-Path $To $_.Name) $SkipNames } else { Copy-Item $_.FullName (Join-Path $To $_.Name) -Force }
    }
}
Copy-Item (Join-Path $root 'ViceCity.exe'), (Join-Path $root 'README.txt'), (Join-Path $root 'LICENSE') $stage -Force
Copy-Tree (Join-Path $root 'README FILES') (Join-Path $stage 'README FILES')
New-Item -ItemType Directory -Force (Join-Path $stage 'Game') | Out-Null
$start = Join-Path $root 'Game\START HERE.txt'
if (Test-Path $start) { Copy-Item $start (Join-Path $stage 'Game') -Force }
$rt = Join-Path $stage 'Runtime'
New-Item -ItemType Directory -Force (Join-Path $rt 'bin') | Out-Null
foreach ($f in 'vicecity.exe', 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    $p = Join-Path $program "bin\$f"; if (Test-Path $p) { Copy-Item $p (Join-Path $rt 'bin') -Force }
}
Copy-Tree (Join-Path $program 'bin\shader-replace') (Join-Path $rt 'bin\shader-replace')
# (the author's own config stays home: setup.ps1 writes a new config\vicecity.ini)
Copy-Tree (Join-Path $program 'config') (Join-Path $rt 'config') @('vicecity.ini', 'controls.ini', 'settings.ini')
Copy-Tree (Join-Path $program 'Icons') (Join-Path $rt 'Icons')
Copy-Tree (Join-Path $program 'launcher') (Join-Path $rt 'launcher')
Copy-Tree (Join-Path $program 'presets') (Join-Path $rt 'presets')
# (developer-only tool folders stay home: build output, work files, the shader test harness)
Copy-Tree (Join-Path $program 'tools') (Join-Path $rt 'tools') @('work', 'target', 'psoharness')
$inst = Join-Path $program 'installers'
if (Test-Path $inst) { Copy-Tree $inst (Join-Path $rt 'installers') @('Setup.cs') }
# the folders that must exist (the list is kept in the repository; the AI and developer folders are not part of a user's copy)
$list = Join-Path $root 'AI Files\Tools\empty-folders.txt'
$keep = @('Game', 'Game\Caches', 'Game\Player Data', 'Runtime\Data', 'Runtime\logs', 'Tests\AI\Logs_Notes', 'Tests\AI\Recordings_Photos', 'Tests\User\Logs_Notes', 'Tests\User\Recordings_Photos')
foreach ($f in $keep) { New-Item -ItemType Directory -Force (Join-Path $stage $f) | Out-Null }
New-Item -ItemType Directory -Force (Join-Path $stage 'AI Files\Tools') | Out-Null
if (Test-Path $list) { Copy-Item $list (Join-Path $stage 'AI Files\Tools') -Force }
$files = @(Get-ChildItem $stage -Recurse -File)
$mb = [math]::Round(($files | Measure-Object Length -Sum).Sum / 1MB, 1)
"  $($files.Count) files, $mb MB in $stage"
# a release must not carry anything of the author's
$bad = @($files | Where-Object { $_.Name -match '^(vicecity\.ini|controls\.ini|profiles\.json|settings\.ini)$' -or $_.Extension -in '.log', '.mkv' -or $_.FullName -match '\\(source|target|\.git)\\' })
if ($bad.Count) { $bad | ForEach-Object { '  NOT ALLOWED: ' + $_.FullName }; throw 'the staged tree holds files that must not ship' }
$text = $files | Where-Object { $_.Extension -in '.ps1', '.txt', '.ini', '.cs', '.md', '.json' }
# (a Windows user-profile path of somebody's PC, or an e-mail address, must not ship; the public repository name is meant to)
$mine = @($text | Select-String -Pattern '[A-Za-z]:\\\\Users\\\\(?!Public\\\\|Default\\\\|%|<|username|YourName)[^\\\\\s]+\\\\', '[\w.+-]+@(gmail|outlook|hotmail|yahoo|proton)\.[a-z]+' -List)
if ($mine.Count) { $mine | ForEach-Object { '  PERSONAL NAME in ' + $_.Path }; throw 'the staged tree holds a personal name' }

Step 'portable zip'
$zip = Join-Path $Out "ViceCity-Portable-$Version.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -CompressionLevel Optimal
"  $zip  ({0:N1} MB)" -f ((Get-Item $zip).Length / 1MB)

Step 'installer'
$setupExe = Join-Path $Out "ViceCity-Setup-$Version.exe"
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $tools 'build-installer-exe.ps1') -Zip $zip -Out $setupExe -Version $Version
if (-not (Test-Path $setupExe)) { throw 'the installer was not built' }
"  $setupExe  ({0:N1} MB)" -f ((Get-Item $setupExe).Length / 1MB)

Step 'checksums'
$sums = foreach ($f in $zip, $setupExe) { (Get-FileHash $f -Algorithm SHA256).Hash.ToLower() + '  ' + (Split-Path -Leaf $f) }
Set-Content (Join-Path $Out 'SHA256SUMS.txt') $sums -Encoding ascii
$sums
''
"DONE. Version $Version, files in $Out"
