# check-game.ps1: the automatic "are the game files where, and what, the program expects" step. play.ps1 runs it before every
# launch. It compares the Game folder with config\game-layout.txt (one line per game file: size in bytes, two spaces, path inside the
# game folder) and makes the folder match it.
#
# THE RULES (applied in this order, each one only when it is needed; the log lists every change):
#   R1 right size at the right place ............ left alone.
#   R2 file missing from its place, but the same name AND size exists elsewhere in Game ... MOVED into place (wrong sub-folder,
#      wrapper folder such as Game\Game\..., other letter case of a folder name). Moves, never copies.
#   R3 a file is in place but has the WRONG SIZE (incomplete copy, other game version, corrupt), and a file with the right name
#      and size exists elsewhere in Game ... the bad file is DELETED and the good one is MOVED over it (an overwrite on purpose:
#      keeping the bad file would leave the game broken).
#   R4 a file is missing, or has the wrong size, and no good one exists in Game, but a SOURCE folder is set (-Source, or game_source in config\vicecity.ini, e.g. the read-only master copy) that holds a file of the right size ... it is COPIED from
#      the source over/into its place (the source is only read, never changed), and the copy's size is verified.
#   R5 still missing or wrong ................... reported by name; exit code 1 (the game will not run until they are supplied).
#   R6 UNUSED files (anything in Game that is not in the layout, except the project's own START HERE.txt and README.txt at the top of Game, and the Caches and Player Data folders) ... DELETED, each one logged with its size, and folders left
#      empty are removed. Safety: only when the folder matches the layout's game version (game_scarlett_master.exe has the
#      expected size) AND the unused set is small (at most 50 files and 10 GB). A bigger set means "this is probably a different
#      game version or a wrong layout file": nothing is deleted, the set is reported, and -ForceDelete lets it go through.
#   Nothing outside the game folder is ever touched, except reading the source. -Check shows everything above without doing it.
#
#   launcher\check-game.ps1                    check and repair (what play.ps1 does)
#   launcher\check-game.ps1 -Check             only report what the rules would do; change nothing
#   launcher\check-game.ps1 -WriteLayout       (re)write game-layout.txt from the folder as it is NOW (after a game update, or on a
#                                         machine whose game folder is known to be correct)
#   -GameDir <dir> -Layout <file> -Source <dir>   other folder / layout file / source folder (tests)
#   -ForceDelete                          allow R6 for a large unused set
# Log: logs\game-repair.log (date, action, paths). Exit code: 0 = every game file is in place now, 1 = something is missing/wrong.
param([string]$GameDir = '', [string]$Layout = '', [string]$Source = '', [switch]$Check, [switch]$WriteLayout, [switch]$ForceDelete, [switch]$Quiet)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'vc-config.ps1')
$cfg = Get-VcConfig                                   # config\vicecity.ini: game_dir, game_source
if (-not $Layout) { $Layout = Join-Path $here 'config\game-layout.txt' }
if (-not $GameDir) { $GameDir = $cfg['game_dir'] }
if (-not $Source) { $Source = $cfg['game_source'] }
function Say($m) { if (-not $Quiet) { Write-Host $m } }
if (-not (Test-Path $GameDir)) { Say "check-game: no game folder at $GameDir (run launcher\setup.ps1 -GameDir <folder>)"; exit 1 }
$GameDir = (Resolve-Path $GameDir).Path.TrimEnd('\')
$log = Join-Path $here 'logs\game-repair.log'
function Log($action, $text) {
    if ($Check) { return }
    New-Item -ItemType Directory -Force -Path (Split-Path $log -Parent) | Out-Null
    Add-Content $log ("{0}  {1,-8} {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $action, $text)
}

# The files of the game folder, WITHOUT walking Game\Caches (the program's shader caches: tens of thousands of files, not game files).
function Get-GameFiles {
    Get-ChildItem -LiteralPath $GameDir -File -Force -ErrorAction SilentlyContinue
    foreach ($d in Get-ChildItem -LiteralPath $GameDir -Directory -Force -ErrorAction SilentlyContinue) {
        if ($d.Name -ieq 'Caches' -or $d.Name -ieq 'Player Data') { continue }   # the program's own folders (shader caches, saves): never game files
        Get-ChildItem -LiteralPath $d.FullName -Recurse -File -Force -ErrorAction SilentlyContinue
    }
}
if ($WriteLayout) {
    $rows = Get-GameFiles | Where-Object { $_.Name -ne '.gitkeep' -and -not ($_.DirectoryName -eq $GameDir -and $_.Name -in 'START HERE.txt', 'README.txt') } | Sort-Object FullName |
        ForEach-Object { '{0}  {1}' -f $_.Length, $_.FullName.Substring($GameDir.Length + 1) }
    $rows | Set-Content $Layout -Encoding UTF8
    Say "check-game: wrote $($rows.Count) entries to $Layout"
    exit 0
}
if (-not (Test-Path $Layout)) { Say "check-game: no layout file $Layout (make one with -WriteLayout): skipping the check"; exit 0 }

$expected = [ordered]@{}
foreach ($line in Get-Content $Layout) { if ($line -match '^\s*(\d+)\s\s(.+)$') { $expected[$Matches[2]] = [int64]$Matches[1] } }
if (-not $expected.Count) { Say "check-game: $Layout has no entries: skipping the check"; exit 0 }
$mainRel = 'game_scarlett_master.exe'
$versionOk = $expected.Contains($mainRel) -and (Test-Path -LiteralPath (Join-Path $GameDir $mainRel)) -and ((Get-Item -LiteralPath (Join-Path $GameDir $mainRel)).Length -eq $expected[$mainRel])

# what is in the folder now: name (lower case) -> files
$byName = @{}
foreach ($f in Get-GameFiles) {
    $k = $f.Name.ToLowerInvariant()
    if (-not $byName.ContainsKey($k)) { $byName[$k] = New-Object System.Collections.Generic.List[object] }
    $byName[$k].Add($f)
}
$expectedPaths = @{}; foreach ($rel in $expected.Keys) { $expectedPaths[(Join-Path $GameDir $rel).ToLowerInvariant()] = $true }

$ok = 0; $done = 0; $unfixed = New-Object System.Collections.Generic.List[string]
$used = @{}   # files taken as the good file for some expected path
foreach ($rel in $expected.Keys) {
    $dest = Join-Path $GameDir $rel; $size = $expected[$rel]
    $have = Test-Path -LiteralPath $dest
    if ($have -and (Get-Item -LiteralPath $dest).Length -eq $size) { $ok++; continue }                      # R1
    $badSize = if ($have) { (Get-Item -LiteralPath $dest).Length } else { -1 }
    # a good file elsewhere in Game: right name, right size, not itself at an expected place
    $name = (Split-Path $rel -Leaf).ToLowerInvariant()
    $cand = @()
    if ($byName.ContainsKey($name)) {
        $cand = @($byName[$name] | Where-Object { $_.Length -eq $size -and $_.FullName -ne $dest -and -not $used[$_.FullName.ToLowerInvariant()] -and -not $expectedPaths[$_.FullName.ToLowerInvariant()] })
    }
    if ($cand.Count) {                                                                                      # R2 / R3
        $from = $cand[0].FullName
        $used[$from.ToLowerInvariant()] = $true
        $why = if ($have) { "R3 overwrite: $rel is $badSize bytes, expected $size; the bad file is deleted, this one is moved over it" } else { "R2 move: $rel" }
        Say "  $why   (from $($from.Substring($GameDir.Length + 1)))"
        if (-not $Check) {
            New-Item -ItemType Directory -Force -Path (Split-Path $dest -Parent) | Out-Null
            if ($have) { Remove-Item -LiteralPath $dest -Force; Log 'DELETE' "$dest ($badSize bytes, wrong size)" }
            Move-Item -LiteralPath $from -Destination $dest
            Log $(if ($have) { 'OVERWRITE' } else { 'MOVE' }) "$from  ->  $dest"
        }
        $done++; continue
    }
    if ($Source -and (Test-Path -LiteralPath (Join-Path $Source $rel)) -and (Get-Item -LiteralPath (Join-Path $Source $rel)).Length -eq $size) {   # R4
        Say "  R4 copy from source: $rel ($([math]::Round($size / 1MB)) MB)"
        if (-not $Check) {
            New-Item -ItemType Directory -Force -Path (Split-Path $dest -Parent) | Out-Null
            Copy-Item -LiteralPath (Join-Path $Source $rel) -Destination $dest -Force
            if ((Get-Item -LiteralPath $dest).Length -ne $size) { $unfixed.Add("$rel (copy from the source has the wrong size)"); continue }
            Log 'COPY' "$(Join-Path $Source $rel)  ->  $dest"
        }
        $done++; continue
    }
    $unfixed.Add($(if ($have) { "$rel (is $badSize bytes, expected $size; no good copy found)" } else { "$rel (missing; not found in the game folder or the source)" }))   # R5
}

# R6: unused files
$unused = @()
if ($true) {
    foreach ($f in Get-GameFiles) {
        if ($f.Name -eq '.gitkeep') { continue }
        if ($f.DirectoryName -eq $GameDir -and $f.Name -in 'START HERE.txt', 'README.txt') { continue }
        if ($f.FullName.StartsWith((Join-Path $GameDir 'Caches') + '\', [StringComparison]::OrdinalIgnoreCase)) { continue }   # the program's own shader caches (Game\Caches\<card>), not game files
        if ($f.FullName.StartsWith((Join-Path $GameDir 'Player Data') + '\', [StringComparison]::OrdinalIgnoreCase)) { continue }   # the saves and settings (Game\Player Data\<card>), never deleted
        if (-not $expectedPaths[$f.FullName.ToLowerInvariant()] -and -not $used[$f.FullName.ToLowerInvariant()]) { $unused += $f }
    }
}
if ($unused.Count) {
    $bytes = ($unused | Measure-Object Length -Sum).Sum
    $small = ($unused.Count -le 50 -and $bytes -le 10GB)
    if (-not $versionOk) {
        Say "check-game: $($unused.Count) unused file(s) ($([math]::Round($bytes / 1MB)) MB) but game_scarlett_master.exe does not match the layout (other game version?): nothing deleted."
    } elseif (-not $small -and -not $ForceDelete) {
        Say "check-game: $($unused.Count) unused file(s) ($([math]::Round($bytes / 1MB)) MB) is more than the safe limit (50 files, 10 GB): nothing deleted. Look at them, then run launcher\check-game.ps1 -ForceDelete."
        $unused | Select-Object -First 8 | ForEach-Object { Say "  unused: $($_.FullName.Substring($GameDir.Length + 1))" }
    } else {
        foreach ($f in $unused) {
            Say "  R6 delete unused: $($f.FullName.Substring($GameDir.Length + 1)) ($($f.Length) bytes)"
            if (-not $Check) { Remove-Item -LiteralPath $f.FullName -Force; Log 'DELETE' "$($f.FullName) ($($f.Length) bytes, not in the layout)" }
            $done++
        }
    }
}
if (-not $Check -and $done) {
    Get-ChildItem $GameDir -Recurse -Directory -Force | Where-Object { $_.FullName -ne (Join-Path $GameDir 'Caches') -and $_.FullName -notlike (Join-Path $GameDir 'Caches\*') -and $_.FullName -ne (Join-Path $GameDir 'Player Data') -and $_.FullName -notlike (Join-Path $GameDir 'Player Data\*') } | Sort-Object { $_.FullName.Length } -Descending | ForEach-Object {
        if (-not (Get-ChildItem -LiteralPath $_.FullName -Force | Select-Object -First 1)) { Remove-Item -LiteralPath $_.FullName -Force }
    }
}
if ($unfixed.Count) {
    Say "check-game: $($unfixed.Count) game file(s) are still missing or wrong; the game will not run until they are supplied:"
    $unfixed | Select-Object -First 12 | ForEach-Object { Say "  $_" }
}
if (-not $done -and -not $unfixed.Count -and -not $unused.Count) { Say "check-game: all $ok game files are in place" }
elseif (-not $unfixed.Count) { Say $(if ($Check) { "check-game: would change $done item(s); nothing was changed (-Check)" } else { "check-game: fixed $done item(s); log: $log" }) }
if ($unfixed.Count) { exit 1 }
if ($Check -and $done) { exit 1 }
exit 0
