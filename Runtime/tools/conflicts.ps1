# conflicts.ps1 (helper for the unification): list and resolve diff3 conflict hunks.
#   conflicts.ps1 -List  [-Match <path regex>] [-From n -Count m]     show hunks (id = <file>#<n>) as  ours | base | fork  (first lines)
#   conflicts.ps1 -Resolve "<id>=O|T|B|X; ..." [-File <rel path>]       O keep ours, T take fork, B both (ours then fork), X base
#   conflicts.ps1 -Auto <rule>                                           rules: whitespace (hunks whose sides differ only in whitespace -> ours)
param([switch]$List, [string]$Resolve = '', [string]$Auto = '', [string]$Match = '', [int]$From = 0, [int]$Count = 30, [int]$Lines = 7, [string]$Root = 'C:\Program Files (x86)\Personal Projects\Lowend_ViceCity\Runtime\source')
function Hunks([string]$path) {
    $t = [IO.File]::ReadAllText($path); $crlf = $t.Contains("`r`n"); $lines = $t.Replace("`r`n", "`n").Split("`n")
    $out = @(); $i = 0
    while ($i -lt $lines.Count) {
        if ($lines[$i].StartsWith('<<<<<<< ')) {
            $start = $i; $o = @(); $b = @(); $f = @(); $i++
            while (-not $lines[$i].StartsWith('||||||| ')) { $o += $lines[$i]; $i++ }; $i++
            while (-not $lines[$i].StartsWith('=======')) { $b += $lines[$i]; $i++ }; $i++
            while (-not $lines[$i].StartsWith('>>>>>>> ')) { $f += $lines[$i]; $i++ }
            $out += [pscustomobject]@{ Start = $start; End = $i; O = $o; B = $b; F = $f }
        }
        $i++
    }
    [pscustomobject]@{ Lines = $lines; Hunks = $out; Crlf = $crlf }
}
function Files { Get-ChildItem $Root -Recurse -File -Include *.rs,*.cpp,*.toml,*.json,*.hlsl,*.h,*.md | Where-Object { $_.FullName -notmatch '\\target\\' } | Where-Object { (Select-String -Path $_.FullName -Pattern '^<<<<<<< ours' -Quiet) } | ForEach-Object { $_.FullName } }
function Apply([string]$path, [hashtable]$choice) {
    $h = Hunks $path; $res = New-Object System.Collections.Generic.List[string]; $pos = 0; $n = 0
    foreach ($x in $h.Hunks) {
        for ($k = $pos; $k -lt $x.Start; $k++) { $res.Add($h.Lines[$k]) }
        $c = $choice["$n"]
        if (-not $c) { for ($k = $x.Start; $k -le $x.End; $k++) { $res.Add($h.Lines[$k]) } }
        else { switch ($c) { 'O' { $x.O | ForEach-Object { $res.Add($_) } } 'T' { $x.F | ForEach-Object { $res.Add($_) } } 'B' { $x.O | ForEach-Object { $res.Add($_) }; $x.F | ForEach-Object { $res.Add($_) } } 'X' { $x.B | ForEach-Object { $res.Add($_) } } } }
        $pos = $x.End + 1; $n++
    }
    for ($k = $pos; $k -lt $h.Lines.Count; $k++) { $res.Add($h.Lines[$k]) }
    $text = ($res -join "`n"); if ($h.Crlf) { $text = $text.Replace("`n", "`r`n") }
    $orig = [IO.File]::ReadAllBytes($path); $bom = ($orig.Length -ge 3 -and $orig[0] -eq 0xEF -and $orig[1] -eq 0xBB -and $orig[2] -eq 0xBF)
    [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($bom)))
}
if ($Auto -eq 'whitespace') {
    foreach ($f in (Files)) { $h = Hunks $f; $ch = @{}; $n = 0; foreach ($x in $h.Hunks) { if ((($x.O -join '') -replace '\s', '') -eq (($x.F -join '') -replace '\s', '')) { $ch["$n"] = 'O' }; $n++ }; if ($ch.Count) { Apply $f $ch; "auto-whitespace: $($ch.Count) in $($f.Substring($Root.Length+1))" } }
    return
}
if ($Resolve) {
    $by = @{}; foreach ($pair in ($Resolve -split ';' | Where-Object { $_.Trim() })) { $id, $c = $pair.Trim() -split '=', 2; $file, $n = $id -split '#'; if (-not $by[$file]) { $by[$file] = @{} }; $by[$file][$n] = $c.Trim() }
    foreach ($file in $by.Keys) { $p = Join-Path $Root $file; Apply $p $by[$file]; "resolved $($by[$file].Count) in $file" }
    return
}
if ($List) {
    $all = @(); foreach ($f in (Files)) { $rel = $f.Substring($Root.Length + 1); if ($Match -and $rel -notmatch $Match) { continue }; $h = Hunks $f; $n = 0; foreach ($x in $h.Hunks) { $all += [pscustomobject]@{ Id = "$rel#$n"; X = $x; Line = $x.Start + 1 }; $n++ } }
    "{0} open hunks{1}" -f $all.Count, $(if ($Match) { " matching $Match" })
    foreach ($a in ($all | Select-Object -Skip $From -First $Count)) {
        "=== $($a.Id)  (line $($a.Line); ours $($a.X.O.Count) / base $($a.X.B.Count) / fork $($a.X.F.Count) lines)"
        '--- OURS'; $a.X.O | Select-Object -First $Lines | ForEach-Object { '  ' + $_.Substring(0, [Math]::Min(150, $_.Length)) }
        '--- FORK'; $a.X.F | Select-Object -First $Lines | ForEach-Object { '  ' + $_.Substring(0, [Math]::Min(150, $_.Length)) }
    }
}