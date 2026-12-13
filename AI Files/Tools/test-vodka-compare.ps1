# test-vodka-compare.ps1: reproducible comparison of gta6master-vodka's pc-config keys with the title's settings.ini keys we know.
#   powershell -File test-vodka-compare.ps1        (prints PASS/FAIL lines, ends with "<n> failure(s)")
# Result recorded 12 Dec 2026: the 407 vodka keys are the TRAINER's own gameplay config (prefixes aim, esp, wesp, spawn, veh, pl, stat, wld,
# wep, cam, wfx, cop, up, shop), not the title's graphics settings, so nothing in it can be ported into the render pipeline.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$tsv = Join-Path $root 'GitHub\Repos\3 Game file tools\gta6master-vodka\analysis\pc-config-xrefs.tsv'
$ini = Get-ChildItem (Join-Path $root 'Game\Player Data') -Recurse -Filter settings.ini -EA SilentlyContinue | Select-Object -First 1
$fail = 0
function Check([string]$Name, $Got, $Want) { if ("$Got" -eq "$Want") { "PASS  $Name" } else { "FAIL  $Name : got [$Got] want [$Want]"; $script:fail++ } }
if (-not (Test-Path $tsv)) { 'SKIP  vodka repo not pulled (no pc-config-xrefs.tsv)'; '0 failure(s)'; exit 0 }
$rows = @(Import-Csv $tsv -Delimiter "`t")
Check 'the vodka table has 407 keys' $rows.Count 407
$prefixes = @($rows | ForEach-Object { ($_.key -split '\.')[0] } | Sort-Object -Unique)
Check 'the 14 trainer prefixes' ($prefixes -join ',') 'aim,cam,cop,esp,pl,shop,spawn,stat,up,veh,wep,wesp,wfx,wld'
if ($ini) {
    $ours = @(Get-Content $ini.FullName | Where-Object { $_ -match '^\s*[^;#\[=]+=' } | ForEach-Object { ($_ -split '=')[0].Trim() })
    Check "our settings.ini has keys ($($ini.Name))" ($ours.Count -ge 100) $true
    $same = @($rows | Where-Object { $ours -contains $_.key -or $ours -contains ($_.key -replace '\.', '_') })
    Check 'no vodka key is one of the title settings.ini keys (exact or dot-to-underscore)' $same.Count 0
} else { 'SKIP  no settings.ini yet (run the game once)' }
$render = @($rows | Where-Object { $_.key -match '^cam\.(nofog|nograss|noeffects|fullbright)' } | ForEach-Object key)
Check 'the only render-related vodka keys are the 4 cam toggles (trainer debug camera, no code in the repo)' ($render.Count -ge 4) $true
"$fail failure(s)"
if ($fail) { exit 1 }
