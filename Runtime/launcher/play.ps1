# play.ps1: the launcher screen (ViceCity.exe in the workspace root starts it). Shows the saved profiles (a profile = a name, Xbox
# mode S or X, a graphics card and a quality preset Low/Medium/High), lets you launch one, add a new one, or delete one, then
# checks the game folder (check-game.ps1) and starts the game (start-game.ps1). Profiles are stored in Data\profiles.json next to
# the program; the last one used is the Enter default.
#   ViceCity.exe                               profile screen (first run: asks mode, card, preset, saves a profile)
#   launcher\play.ps1 -Profile "Name"          launch that profile, no questions
#   launcher\play.ps1 -New                     go straight to creating a new profile
#   launcher\play.ps1 -Mode S -Card 1 -Preset Low   no profile screen, nothing saved (Card = number in the list, 1 = first)
#   launcher\play.ps1 ... -Windowed -Ultrawide every other switch of start-game.ps1 is passed on
#   launcher\play.ps1 -Warmup                  only build this profile's pipeline cache, then exit
#   launcher\play.ps1 -DryRun                  show what would be launched (and what the game-folder check would change), start nothing
param([ValidateSet('', 'S', 'X')][string]$Mode = '', [int]$Card = 0, [ValidateSet('', 'Low', 'Medium', 'High')][string]$Preset = '', [string]$Profile = '', [switch]$New,
      [switch]$Print, [Parameter(ValueFromRemainingArguments = $true)]$Rest)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot      # the program folder
$bin = Join-Path $here 'bin'
$exe = Join-Path $bin 'vicecity.exe'
if (-not (Test-Path $exe)) { throw "no ${exe} - run launcher\setup.ps1 first" }
$store = Join-Path $here 'Data\profiles.json'

# The cards, saved profiles and the preset suggestion are shared with the window wizard (launcher\vc-profiles.ps1).
. (Join-Path $PSScriptRoot 'vc-profiles.ps1')
$cards = @(Get-VcCards $exe)
if (-not $cards) { throw 'no graphics card found (is a D3D12 driver installed?)' }

function Load-Profiles { Get-VcProfiles $store }
function Save-Profiles($db) { Save-VcProfiles $store $db }
function Ask-Mode {
    Write-Host ''
    Write-Host 'Graphics mode:'
    Write-Host '  S  Xbox Series S  - lower memory use, the right choice for cards with 4-8 GB'
    Write-Host '  X  Xbox Series X  - full console settings, needs a card with 10 GB or more'
    $best = $cards | Sort-Object Mb -Descending | Select-Object -First 1
    $default = if ($best.Mb -ge 10000) { 'X' } else { 'S' }
    $answer = Read-Host "Mode [S/X] (Enter = $default)"
    $m = if ($answer.Trim()) { $answer.Trim().ToUpperInvariant().Substring(0, 1) } else { $default }
    if ($m -notin 'S', 'X') { throw "not a mode: $answer" }
    return $m
}
function Ask-Card {
    if ($cards.Count -eq 1) { return 1 }
    Write-Host ''
    Write-Host 'Graphics card:'
    for ($i = 0; $i -lt $cards.Count; $i++) { Write-Host ("  {0}  {1}  ({2:N1} GB)" -f ($i + 1), $cards[$i].Name, ($cards[$i].Mb / 1024)) }
    $answer = Read-Host 'Card number (Enter = 1)'
    $n = if ($answer.Trim()) { [int]$answer } else { 1 }
    if ($n -lt 1 -or $n -gt $cards.Count) { throw "no card number $n (1 to $($cards.Count))" }
    return $n
}
function Suggest-Preset($c) { Get-VcSuggestedPreset $c }
function Ask-Preset($c) {
    $default = Suggest-Preset $c
    Write-Host ''
    Write-Host 'Quality preset:'
    Write-Host '  Low     about 4 GB cards (GTX 1650 class): 30 fps, smaller streaming pool'
    Write-Host '  Medium  6-8 GB cards (RTX 3050 class): 30 fps, the full streaming pool'
    Write-Host '  High    10 GB or more: 60 fps, big pool, DLSS/FSR quality'
    $answer = (Read-Host "Preset [Low/Medium/High] (Enter = $default)").Trim()
    if (-not $answer) { return $default }
    $p = @('Low', 'Medium', 'High') | Where-Object { $_ -like "$answer*" } | Select-Object -First 1
    if (-not $p) { throw "not a preset: $answer" }
    return $p
}
function New-Profile($db) {
    $m = Ask-Mode
    $c = $cards[(Ask-Card) - 1]
    $pr = Ask-Preset $c
    $suggest = "Series $m $pr - $($c.Name)"
    $n = (Read-Host "Profile name (Enter = $suggest)").Trim()
    if (-not $n) { $n = $suggest }
    $p = [pscustomobject]@{ name = $n; mode = $m; preset = $pr; card = $c.Name; cardMb = $c.Mb }
    $db.profiles = @($db.profiles | Where-Object { $_.name -ne $n }) + $p   # same name replaces the old one
    $db.last = $n
    Save-Profiles $db
    Write-Host "Saved profile '$n'."
    return $p
}
function Find-Card($p) {
    # By name (the number can change when cards are added or removed); falls back to the first card.
    $c = $cards | Where-Object { $_.Name -eq $p.card } | Select-Object -First 1
    if (-not $c) { Write-Host "Card '$($p.card)' is not in this PC any more, using '$($cards[0].Name)'."; $c = $cards[0] }
    return $c
}

$chosen = $null
if ($Mode -or $Card -gt 0) {
    # Explicit switches: no profile screen, nothing saved.
    if (-not $Mode) { $Mode = Ask-Mode }
    if ($Card -lt 1) { $Card = Ask-Card }
    if ($Card -gt $cards.Count) { throw "no card number $Card (1 to $($cards.Count))" }
    $chosen = $cards[$Card - 1]
    if (-not $Preset) { $Preset = Suggest-Preset $chosen }
    $label = 'unsaved'
} else {
    $db = Load-Profiles
    $pick = $null
    if ($Profile) {
        $pick = $db.profiles | Where-Object { $_.name -eq $Profile } | Select-Object -First 1
        if (-not $pick) { throw "no saved profile named '$Profile'" }
    } elseif ($New -or $db.profiles.Count -eq 0) {
        if ($db.profiles.Count -eq 0) { Write-Host 'No profiles yet - let us make the first one.' }
        $pick = New-Profile $db
    } else {
        while (-not $pick) {
            Write-Host ''
            Write-Host 'Profiles:'
            for ($i = 0; $i -lt $db.profiles.Count; $i++) {
                $p = $db.profiles[$i]
                $mark = if ($p.name -eq $db.last) { '  (last used)' } else { '' }
                $pp = if ($p.preset) { $p.preset } else { 'Medium' }
                Write-Host ("  {0}  {1}  -  Series {2}, {3}, {4}{5}" -f ($i + 1), $p.name, $p.mode, $pp, $p.card, $mark)
            }
            Write-Host '  N  New profile       D  Delete a profile'
            $answer = (Read-Host 'Pick a number (Enter = last used)').Trim()
            if (-not $answer) { $pick = $db.profiles | Where-Object { $_.name -eq $db.last } | Select-Object -First 1; if (-not $pick) { $pick = $db.profiles[0] } }
            elseif ($answer -match '^[Nn]') { $pick = New-Profile $db }
            elseif ($answer -match '^[Dd]') {
                $d = (Read-Host 'Delete which number').Trim()
                if ($d -match '^\d+$' -and [int]$d -ge 1 -and [int]$d -le $db.profiles.Count) {
                    $gone = $db.profiles[[int]$d - 1]
                    $db.profiles = @($db.profiles | Where-Object { $_.name -ne $gone.name })
                    if ($db.last -eq $gone.name) { $db.last = '' }
                    Save-Profiles $db
                    Write-Host "Deleted '$($gone.name)'."
                    if ($db.profiles.Count -eq 0) { $pick = New-Profile $db }
                }
            }
            elseif ($answer -match '^\d+$' -and [int]$answer -ge 1 -and [int]$answer -le $db.profiles.Count) { $pick = $db.profiles[[int]$answer - 1] }
            else { Write-Host "not a choice: $answer" }
        }
    }
    $Mode = $pick.mode
    $Preset = if ($pick.preset) { $pick.preset } else { 'Medium' }
    $chosen = Find-Card $pick
    $label = $pick.name
    if ($db.last -ne $pick.name) { $db.last = $pick.name; Save-Profiles $db }
}

# Before every launch: are the game files where the program expects them? A wrong sub-folder or a wrapper folder is fixed by
# MOVING files into place (launcher\check-game.ps1; never copies, overwrites or deletes; moves are logged in logs\game-repair.log).
# With -DryRun it only reports.
$checkArgs = @(); if ($Rest -contains '-DryRun') { $checkArgs += '-Check' }
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'check-game.ps1') @checkArgs

$supportNote = Get-VcSupportNote $chosen
if ($supportNote) { Write-Host $supportNote -ForegroundColor Yellow }
$args_ = @('-AdapterIndex', $chosen.Index, '-Preset', $Preset)
if ($Mode -eq 'S') { $args_ += '-SeriesS' }
if ($Rest) { $args_ += $Rest }
Write-Host ''
Write-Host ("[{0}] Series {1}, {2} preset, on {3}" -f $label, $Mode, $Preset, $chosen.Name)
if ($Print) { Write-Host ('start-game.ps1 ' + ($args_ -join ' ')); return }
# As its own process, so the switches are read as switches (splatting an array would pass them positionally).
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'start-game.ps1') @args_
exit $LASTEXITCODE
