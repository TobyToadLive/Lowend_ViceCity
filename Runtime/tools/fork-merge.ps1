# fork-merge.ps1: per-file 3-way merge of a fork of LarpCity onto Runtime\source (the unification, 13 Dec 2026).
#   fork-merge.ps1 -Fork amer -Prepare -Base a5d03aaf      export upstream-at-base and the fork from the pulled repos, run rename-upstream-files.ps1 on both copies
#   fork-merge.ps1 -Fork amer -Report                      count clean / new / conflicting files (writes nothing into the tree)
#   fork-merge.ps1 -Fork amer -Apply [-SkipShaders]        write clean merges, copy new files, write CONFLICTS WITH diff3 MARKERS (<<<<<<< ours / ||||||| base / >>>>>>> fork); list in <work>\conflicts-<fork>.txt
# Work area: C:\amer-test\merge (outside the project). Needs the fork pulled with AI Files\Tools\pull-repo.ps1 and added as a remote of larpcity-upstream
# (git remote add amer <path>; git fetch amer). Shader replacements (shaders\replace) are chosen per shader, not merged: use -SkipShaders.
param([Parameter(Mandatory)][ValidateSet('amer','vodka','fox')][string]$Fork, [string]$Base = '', [switch]$Prepare, [switch]$Report, [switch]$Apply, [switch]$SkipShaders, [string]$PreferFork = '', [string]$KeepMarkers = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)          # workspace root
$ours = Join-Path $root 'Runtime\source'
$up = Join-Path $root 'GitHub\Repos\1 LarpCity (the base)\larpcity-upstream'
$w = 'C:\amer-test\merge'
$paths = @('crates', 'apps', 'shaders', 'locales')
function Export-Tree([string]$Rev, [string]$Dest) {
    if (Test-Path $Dest) { Remove-Item $Dest -Recurse -Force }
    New-Item -ItemType Directory $Dest | Out-Null
    $have = @($paths | Where-Object { (& git -C $up ls-tree --name-only $Rev -- $_ 2>$null) })
    $tar = "$Dest.tar"; & git -C $up archive -o $tar $Rev @have; tar -xf $tar -C $Dest; Remove-Item $tar
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'rename-upstream-files.ps1') -Path $Dest | Out-Null
}
function Rel([string]$Dir) { Get-ChildItem $Dir -Recurse -File | ForEach-Object { $_.FullName.Substring($Dir.Length + 1) } }
if ($Prepare) {
    if (-not $Base) { throw '-Base <upstream commit> is needed' }
    New-Item -ItemType Directory -Force $w | Out-Null
    Export-Tree $Base (Join-Path $w "base-$Fork"); Export-Tree "$Fork/main" (Join-Path $w $Fork)
    "prepared $Fork (base $Base) in $w"; return
}
$base = Join-Path $w "base-$Fork"; $theirs = Join-Path $w $Fork
if (-not (Test-Path $theirs)) { throw "run -Prepare first" }
$baseSet = @{}; foreach ($x in (Rel $base)) { $baseSet[$x] = 1 }
$rows = New-Object System.Collections.Generic.List[object]; $tmp = Join-Path $env:TEMP 'fork-merge.tmp'
foreach ($rel in (Rel $theirs)) {
    if ($SkipShaders -and $rel -like 'shaders\*') { continue }
    $t = Join-Path $theirs $rel; $b = Join-Path $base $rel; $o = Join-Path $ours $rel
    if (-not $baseSet.ContainsKey($rel)) { $rows.Add([pscustomobject]@{ Rel = $rel; Kind = 'NEW'; Hunks = 0 }); if ($Apply -and -not (Test-Path $o)) { New-Item -ItemType Directory -Force (Split-Path $o) | Out-Null; Copy-Item $t $o }; continue }
    if (([IO.File]::ReadAllText($t).Replace("`r`n", "`n") -ceq [IO.File]::ReadAllText($b).Replace("`r`n", "`n"))) { continue }
    if (-not (Test-Path $o)) { $rows.Add([pscustomobject]@{ Rel = $rel; Kind = 'MISSING'; Hunks = 0 }); continue }
    # ours may be CRLF, the exported fork/base are LF: merge on LF, restore the file's own endings when writing
    $tmpB = "$tmp.base"; $tmpT = "$tmp.fork"; $u8 = New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText($tmp, ([IO.File]::ReadAllText($o).Replace("`r`n", "`n")), $u8)
    [IO.File]::WriteAllText($tmpB, ([IO.File]::ReadAllText($b).Replace("`r`n", "`n")), $u8)
    [IO.File]::WriteAllText($tmpT, ([IO.File]::ReadAllText($t).Replace("`r`n", "`n")), $u8)
    # -PreferFork <regex>: for those paths a conflicting hunk takes the FORK's side (git merge-file --theirs); -KeepMarkers <regex> overrides it (our own areas stay marked)
    $favor = if ($PreferFork -and $rel -match $PreferFork -and -not ($KeepMarkers -and $rel -match $KeepMarkers)) { '--theirs' } else { '--diff3' }
    $text = & git merge-file -p $favor -L ours -L base -L $Fork $tmp $tmpB $tmpT 2>$null; $c = $LASTEXITCODE
    if ($favor -eq '--theirs') { $conflicted = $c; $c = 0; if ($conflicted -gt 0) { $rows.Add([pscustomobject]@{ Rel = $rel; Kind = 'FORK-WON'; Hunks = $conflicted }) } }
    $rows.Add([pscustomobject]@{ Rel = $rel; Kind = $(if ($c -eq 0) { 'CLEAN' } else { 'CONFLICT' }); Hunks = $c })
    if ($Apply -and $c -ge 0) {
        # keep the file's own line endings and BOM
        $orig = [IO.File]::ReadAllBytes($o); $bom = ($orig.Length -ge 3 -and $orig[0] -eq 0xEF -and $orig[1] -eq 0xBB -and $orig[2] -eq 0xBF)
        $crlf = [Text.Encoding]::UTF8.GetString($orig).Contains("`r`n"); $out = ($text -join "`n"); if ($crlf) { $out = $out.Replace("`n", "`r`n") }
        [IO.File]::WriteAllText($o, $out + $(if ($crlf) { "`r`n" } else { "`n" }), (New-Object Text.UTF8Encoding($bom)))
    }
}
$rows | Group-Object Kind | ForEach-Object { '{0,-10} {1}' -f $_.Name, $_.Count }
'conflict hunks: ' + (($rows | Where-Object Kind -eq 'CONFLICT' | Measure-Object Hunks -Sum).Sum)
if ($Apply) { ($rows | Where-Object { $_.Kind -in 'CONFLICT', 'MISSING' } | ForEach-Object { '{0} {1} {2}' -f $_.Kind, $_.Hunks, $_.Rel }) | Set-Content (Join-Path $w "conflicts-$Fork.txt"); "list: $w\conflicts-$Fork.txt" }