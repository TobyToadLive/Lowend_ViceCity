# test-advanced.ps1: tests of launcher\vc-advanced.ps1 (the launcher's Advanced settings = the game's settings.ini with real controls).
#   powershell -File tools\test-advanced.ps1        prints PASS/FAIL lines and "<n> failure(s)"; nothing real is changed (a temporary copy is edited)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot
. (Join-Path $here 'launcher\vc-config.ps1')
. (Join-Path $here 'launcher\vc-advanced.ps1')
$fail = 0
function Check([string]$Name, $Got, $Want) { if ("$Got" -eq "$Want") { "PASS  $Name" } else { "FAIL  $Name : got [$Got] want [$Want]"; $script:fail++ } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('vc-adv-test-' + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory $tmp | Out-Null
try {
    $fx = Join-Path $tmp 'settings.ini'
    $text = @'
; header comment of the file
; second header line

[picture]

; Resolution. Output size the title renders at: its window. Takes effect at the next start.
; Values: default, 3840x2160, 2560x1080, 1920x1080. Takes effect at the next start (the title makes its window once). LARP_RESOLUTION wins over it.
resolution = 1920x1080   ; my own note

; Exposure (EV). Live brightness offset in EV (-2.0 to +2.0 EV).
; Values: default, -2.0, -1.5, 0.0, +0.25, +2.0. Takes effect at once. LARP_EXPOSURE wins over it.
exposure = default

[layer]

; Advisor. Shows hints. Free text option without a list of values.
advisor_note = hello

; Frame generation. Pictures generated between the title's frames (2x to 6x).
; Values: default, off, 2x, 3x. Takes effect at once.
frame_generation = off
'@
    [IO.File]::WriteAllText($fx, ($text -replace "`r?`n", "`r`n"), (New-Object Text.UTF8Encoding($true)))
    $e = @(Read-VcSettingsFile $fx)
    Check 'fixture: four options read' $e.Count 4
    Check 'section follows the [header]' "$($e[0].Section)|$($e[2].Section)" 'picture|layer'
    Check 'title is the text before the first full stop' $e[0].Title 'Resolution'
    Check 'value without the inline comment' $e[0].Value '1920x1080'
    Check 'allowed values are listed (4, "default" first)' "$($e[0].Values.Count)|$($e[0].Values[0])|$($e[0].Values[3])" '4|default|1920x1080'
    Check 'negative and decimal values survive (-2.0, 0.0, +0.25)' ($e[1].Values -join ' ') 'default -2.0 -1.5 0.0 +0.25 +2.0'
    Check 'the "takes effect" note is kept apart' ($e[0].When -match '^Takes effect at the next start') $true
    Check 'an option without a Values line has an empty list' "$($e[2].Values.Count)|$($e[2].Key)" '0|advisor_note'
    Check 'description text is kept' ($e[0].Text -match 'its window') $true
    $before = [IO.File]::ReadAllText($fx)
    $null = Set-VcSettingsValue $fx 'resolution' '2560x1080'
    $after = [IO.File]::ReadAllText($fx)
    $bl = $before -split "`r`n"; $al = $after -split "`r`n"
    $changed = @(0..($bl.Count - 1) | Where-Object { $bl[$_] -ne $al[$_] })
    Check 'Set changes exactly ONE line' ($changed.Count -eq 1 -and $bl.Count -eq $al.Count) $true
    Check 'the changed line keeps its inline comment' ($al[$changed[0]] -eq 'resolution = 2560x1080 ; my own note') $true
    $raw = [IO.File]::ReadAllBytes($fx)
    Check 'the file keeps its BOM and CRLF' ($raw[0] -eq 0xEF -and $after.Contains("`r`n") -and -not ($after -match "[^`r]`n")) $true
    Check 'read back gives the new value' (@(Read-VcSettingsFile $fx)[0].Value) '2560x1080'
    $null = Set-VcSettingsValue $fx 'frame_generation' '3x'
    Check 'another option can be changed too' (@(Read-VcSettingsFile $fx)[3].Value) '3x'
    $thrown = try { $null = Set-VcSettingsValue $fx 'no_such_option' '1'; $false } catch { $true }
    Check 'an unknown option is refused' $thrown $true
    $thrown = try { $null = Set-VcSettingsValue $fx 'exposure' "1`n2"; $false } catch { $true }
    Check 'a value with a line break is refused' $thrown $true
    Check 'no temporary file is left behind' (Test-Path "$fx.tmp") $false

    # the real file of this PC (when the game has written one): parse a COPY
    $real = @(Find-VcSettingsFiles) | Select-Object -First 1
    if ($real) {
        $cp = Join-Path $tmp 'real.ini'; Copy-Item $real.Path $cp
        $r = @(Read-VcSettingsFile $cp)
        Check "real settings.ini ($($real.Card)): more than 100 options read" ($r.Count -gt 100) $true
        Check 'real settings.ini: every option has a title' (@($r | Where-Object { -not $_.Title }).Count) 0
        $withList = @($r | Where-Object { $_.Values.Count -gt 1 }).Count
        Check "real settings.ini: most options have a list of values ($withList of $($r.Count))" ($withList -gt ($r.Count / 2)) $true
        $odd = @($r | Where-Object { $_.Values.Count -gt 1 -and $_.Values -notcontains $_.Value -and $_.Value -notmatch '^[\d.,+\-x% ]+$' })
        Check "real settings.ini: the current value of a listed option is one of its values ($($odd.Count) odd ones)" ($odd.Count -le 6) $true
        $first = $r[0]; $null = Set-VcSettingsValue $cp $first.Key $first.Value
        Check 'real file: writing a value back unchanged changes nothing' ((Get-FileHash $cp).Hash -eq (Get-FileHash $real.Path).Hash) $true
    } else { 'SKIP  no settings.ini yet (the game writes one at its first start)' }
} finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
"$fail failure(s)"
if ($fail) { exit 1 }
