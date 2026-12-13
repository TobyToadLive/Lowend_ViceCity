# rename-upstream-files.ps1: renames LARP / Larp / larp and VICTORY / VIctory / Victory / victory to ViceCity
# forms in the CONTENT and the NAMES of the files under a folder. Idempotent. Used on this repo and
# on any folder of upstream (LarpCity) files before porting them.
#   rename-upstream-files.ps1 -Path <folder> [-DryRun]
# Kept as they are (attribution and the place upstream lives): "LarpCity" / "larpcity" in any form
# (names, git.larpcity.xyz, larpcity/larp, github.com/larpcity/larp), and the LICENSE file.
#   LARP -> VICECITY   Larp -> ViceCity   larp -> vicecity
#   VICTORY -> VICECITY   Victory / VIctory -> ViceCity   victory -> vicecity
param([Parameter(Mandatory)][string]$Path, [switch]$DryRun)
$ErrorActionPreference = 'Stop'
Set-Location $Path
$latin = [Text.Encoding]::GetEncoding(28591)
$keep = [regex]'(?i)larpcity(?:\.xyz|/larp(?:\.git)?)?'

function Convert-Text([string]$s) {
    $held = New-Object System.Collections.Generic.List[string]
    $s = $keep.Replace($s, { param($m) $held.Add($m.Value); "@@KEEP$($held.Count - 1)@@" })
    $s = $s -creplace 'LARP', 'VICECITY' -creplace 'Larp', 'ViceCity' -creplace 'larp', 'vicecity'
    $s = $s -creplace 'VICTORY', 'VICECITY' -creplace 'VIctory', 'ViceCity' -creplace 'Victory', 'ViceCity' -creplace 'victory', 'vicecity'
    for ($i = 0; $i -lt $held.Count; $i++) { $s = $s.Replace("@@KEEP$i@@", $held[$i]) }
    $s
}

$all = Get-ChildItem -Recurse -File -Force | Where-Object {
    $_.FullName -notmatch '\\(\.git|target|Game|logs|cache|data|\.kilo)\\' -and $_.Name -ne 'LICENSE' }
$changed = 0
foreach ($f in $all) {
    $b = [IO.File]::ReadAllBytes($f.FullName)
    if ($b.Length -eq 0 -or ([Array]::IndexOf($b, [byte]0, 0, [Math]::Min($b.Length, 8192)) -ge 0)) { continue }   # binary
    $raw = $latin.GetString($b)            # byte-exact round trip (UTF-8 stays UTF-8 bytes)
    if ($raw -notmatch '(?i)larp|victory') { continue }
    $new = Convert-Text $raw
    if ($new -ne $raw) { $changed++; if (-not $DryRun) { [IO.File]::WriteAllBytes($f.FullName, $latin.GetBytes($new)) } }
}
"content changed in $changed files"

# names, deepest first
$paths = Get-ChildItem -Recurse -Force | Where-Object { $_.FullName -notmatch '\\(\.git|target|Game|logs|cache|data|\.kilo)\\' -and $_.Name -ne 'LICENSE' -and $_.Name -match '(?i)larp|victory' } |
    Sort-Object { $_.FullName.Length } -Descending
$renamed = 0
foreach ($p in $paths) {
    if ($p.Name -match '(?i)larpcity') { continue }
    $newName = Convert-Text $p.Name
    if ($newName -ne $p.Name) { $renamed++; if (-not $DryRun) { Rename-Item -LiteralPath $p.FullName -NewName $newName } }
}
"renamed $renamed files/folders"
