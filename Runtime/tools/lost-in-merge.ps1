# lost-in-merge.ps1: after a big merge, lists what the tree had BEFORE it and no longer has: Rust functions and VICECITY_* switches (a wholesale take of an upstream crate drops our own additions silently).
#   lost-in-merge.ps1 -Before 73aef49 [-Out file]      compares <Before>:Runtime\source against the working tree (the shader crate is left out: it is kept as AMER ships it)
# Used on 13 Dec 2026 after the AMER merge: it found the lost VICECITY_ADAPTER_INDEX pick (the GTX 1650 run had landed on the RTX 3050) and the Caches/Data exemption of the repo policy.
# Names that exist in tests only (test fn names) are listed too: read them as hints, not as errors. Output is plain text, one name and its old file per line.
param([Parameter(Mandatory)][string]$Before, [string]$Out = '')
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $repo
$files = git ls-tree -r --name-only $Before -- Runtime/source/crates Runtime/source/apps | Where-Object { $_ -match '\.rs$' -and $_ -notmatch 'vicecity-shader' }
$re = '(?m)^\s*(?:pub(?:\([a-z]+\))?\s+)?(?:unsafe\s+)?(?:async\s+)?fn\s+([a-z_0-9]+)'
$oldFn = New-Object 'System.Collections.Generic.Dictionary[string,string]'      # a plain hashtable breaks on a function named "count" or "keys"
$oldEnv = New-Object 'System.Collections.Generic.Dictionary[string,string]'
foreach ($f in $files) {
    $t = (git show "${Before}:$f") -join "`n"
    foreach ($m in [regex]::Matches($t, $re)) { $oldFn[$m.Groups[1].Value] = $f }
    foreach ($m in [regex]::Matches($t, 'VICECITY_[A-Z0-9_]+')) { $oldEnv[$m.Value] = $f }
}
$sb = New-Object Text.StringBuilder
Get-ChildItem (Join-Path $repo 'Runtime\source\crates'), (Join-Path $repo 'Runtime\source\apps') -Recurse -Filter *.rs | Where-Object { $_.FullName -notmatch '\\target\\|vicecity-shader' } | ForEach-Object { [void]$sb.Append([IO.File]::ReadAllText($_.FullName)) }
$text = $sb.ToString()
$newFn = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($m in [regex]::Matches($text, $re)) { [void]$newFn.Add($m.Groups[1].Value) }
$newEnv = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($m in [regex]::Matches($text, 'VICECITY_[A-Z0-9_]+')) { [void]$newEnv.Add($m.Value) }
$lines = @("switches the old tree had and the tree no longer mentions:")
$lines += @($oldEnv.Keys | Where-Object { -not $newEnv.Contains($_) } | Sort-Object | ForEach-Object { "  $_  ($($oldEnv[$_] -replace 'Runtime/source/', ''))" })
$lines += "functions the old tree had and the tree no longer has:"
$lines += @($oldFn.Keys | Where-Object { -not $newFn.Contains($_) } | Sort-Object | ForEach-Object { "  $_  ($($oldFn[$_] -replace 'Runtime/source/', ''))" })
if ($Out) { $lines | Out-File $Out -Encoding utf8; "written $Out ($($lines.Count) lines)" } else { $lines }
