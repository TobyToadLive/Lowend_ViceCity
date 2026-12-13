# start-game.ps1: starts the game with the program of this folder, in its window, and waits for it to end. launcher\play.ps1 (the
# profile screen, started by ViceCity.exe) calls it; you can also call it yourself:
#   start-game.ps1 -SeriesS -AdapterIndex 1 -Preset Low        (-SeriesS: the game sees a Series S, else a Series X)
#   -Preset Low|Medium|High   presets\<name>.ini: frame rate, streaming budget, upscaler (default Medium)
#   -Windowed -Ultrawide -NoUpscale -LowAssets -Warmup -DryRun -Intro -Exe <test build> -Profile -Set "NAME=v;NAME2=v"
#   -NoRecord / -RecordTo <folder>   recording (launcher\vc-record.ps1; settings record_* in config\vicecity.ini, off unless the wizard turned it on)
#   -Detail Potato   fewer and cheaper draws for frame rate alone (launcher\vc-detail.ps1; also `detail = potato` in a preset)
# Settings of this PC: config\vicecity.ini (game_dir, game_source, data_root, optional frame_rate / stream_budget overrides; written
# by launcher\setup.ps1). The shader cache lives in the game folder (Game\Caches\<card>\); the saves, settings.ini and the game's logs are in Game\Player Data\<card>\ (not Game\Data: the game has its own data folder),
# logs\play.log (written anew at each launch).
param([switch]$Intro, [switch]$SeriesS, [int]$AdapterIndex = -1, [string]$Cache = '', [string]$Preset = '',
      [string]$Upscaler = '', [string]$UpscalerMode = '', [switch]$NoUpscale,
      [string]$Exe = '', [switch]$Profile, [string]$Set = '', [string]$Detail = '',
      [switch]$Windowed, [switch]$Ultrawide, [switch]$LowAssets, [switch]$Warmup, [switch]$DryRun, [switch]$NoRecord, [string]$RecordTo = '')
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot             # the program folder
$bin = Join-Path $here 'bin'                         # vicecity.exe, the DLLs, shader-replace\
. (Join-Path $PSScriptRoot 'vc-config.ps1')
. (Join-Path $PSScriptRoot 'vc-detail.ps1')
. (Join-Path $PSScriptRoot 'vc-profiles.ps1')
. (Join-Path $PSScriptRoot 'vc-record.ps1')
$cfg = Get-VcConfig                                  # config\vicecity.ini

$dataRoot = $cfg['data_root']                        # holds Data\ (the caches are in Game\Caches)
$gameDir = $cfg['game_dir']
$title = Join-Path $gameDir 'game_scarlett_master.exe'
if (-not (Test-Path $title)) { throw "no game at ${title}: run launcher\setup.ps1 -GameDir <your game folder>" }

$mem = Get-VcMemory; if ($mem.Warn) { Write-Host "WARNING: $($mem.Warn)" -ForegroundColor Yellow }
if ($mem.HeadroomWarn) { Write-Host "WARNING: $($mem.HeadroomWarn)" -ForegroundColor Yellow }
if ($mem.Advice) { Write-Host "TIP: $($mem.Advice) (launcher\set-pagefile.ps1)" -ForegroundColor Yellow }

# The preset (presets\Low|Medium|High.ini, default Medium), then the overrides in config\vicecity.ini (frame_rate, stream_budget).
if (-not $Preset) { $Preset = 'Medium' }
$presetFile = Join-Path $here "presets\$Preset.ini"
if (-not (Test-Path $presetFile)) { throw "no preset '$Preset': use Low, Medium or High (presets\*.ini)" }
$opt = @{ frame_rate = '30'; stream_budget = 'default'; upscaler = 'auto'; upscaler_mode = 'ultra performance'; detail = 'default' }
$presetValues = Read-VcIni $presetFile
foreach ($k in $presetValues.Keys) { if (-not $opt.ContainsKey($k)) { throw "${presetFile}: not a preset key: $k" } }
foreach ($source in @($presetValues, $cfg)) {
    foreach ($k in @($opt.Keys)) { if ($source.Contains($k)) { $opt[$k] = ([string]$source[$k]).ToLowerInvariant() } }
}
if ($opt['frame_rate'] -notin '30', '40', '60') { throw "frame_rate is 30, 40 or 60, not $($opt['frame_rate']) (preset $Preset or config\vicecity.ini)" }
if ($opt['stream_budget'] -notmatch '^(default|[1-9][0-9]{0,6})$') { throw "stream_budget is default or a number of MB (as 2000), not $($opt['stream_budget'])" }
if ($opt['detail'] -notin 'default', 'potato') { throw "detail is default or potato, not $($opt['detail']) (preset $Preset or config\vicecity.ini)" }
if ($Detail -and $Detail -notin 'Potato') { throw "-Detail is Potato, not $Detail" }
if ($opt['upscaler'] -notin 'auto', 'dlss', 'fsr') { throw "upscaler is auto, dlss or fsr, not $($opt['upscaler'])" }
# Only these switches: none taken over from the shell this is started in.
Get-ChildItem env:VICECITY_* | ForEach-Object { Remove-Item "env:$($_.Name)" }
# Per-card caches and saves: <game folder>\Caches\<card> and <game folder>\Player Data\<card>, the card named like
# "Nvidia 3050" or "AMD 6700 XT" from `vicecity adapters` for the card this run uses
# (-AdapterIndex, default 0). Works for any card; the folders are created on first use.
# Compiled pipelines are specific to the card and driver, so each card keeps its own.
# -Cache overrides the cache folder (a name under Game\Caches, or a full path).
$probe = if ($Exe) { $Exe } else { Join-Path $bin 'vicecity.exe' }
$cardIndex = if ($AdapterIndex -ge 0) { $AdapterIndex } else { 0 }
$cardName = 'Unknown card'; $rawName = ''; $cardMb = 0
if (Test-Path $probe) {
    $line = & $probe adapters 2>$null | Where-Object { $_ -match "^$cardIndex`t" } | Select-Object -First 1
    if ($line) {
        $f = $line -split "`t"
        $rawName = $f[1]; $cardMb = [int64]$f[3]
        $vendor = switch ($f[2]) { '0x10de' { 'Nvidia' } '0x1002' { 'AMD' } '0x8086' { 'Intel' } default { 'GPU' } }
        $model = ($f[1] -replace '\(R\)|\(TM\)|NVIDIA|AMD|Intel|GeForce|Radeon|Graphics|\bRTX\b|\bGTX\b|\bRX\b|\bArc\b|\bwith\b.*', ' ' -replace '\s+', ' ').Trim()
        $cardName = ("$vendor $model").Trim()
    }
}
$cacheName = if ($Cache) { $Cache } else { $cardName }
$env:VICECITY_CACHE_DIR = if ([System.IO.Path]::IsPathRooted($cacheName)) { $cacheName } else { Join-Path (Join-Path $gameDir 'Caches') $cacheName }
$env:VICECITY_DATA_DIR = Join-Path (Join-Path $gameDir 'Player Data') $cardName
New-Item -ItemType Directory -Force $env:VICECITY_CACHE_DIR, $env:VICECITY_DATA_DIR | Out-Null
# -Warmup: only build every pipeline for this card, save them, then exit (no game, no input). Run it once on
# a new card or after an update; it can take 10-30 minutes, later starts are fast.
if ($Warmup) { $env:VICECITY_PRELOAD = '1' }
$env:VICECITY_FRAME_RATE = $opt['frame_rate']
$env:VICECITY_DLSS_PATH = Join-Path $bin 'dlss'
$env:VICECITY_FSR_PATH = Join-Path $bin 'fsr'
# Render-scale (opt-in): render the 3D passes at a lower internal resolution
# and upscale, forced through the pipeline's upscaler override (hooks
# frame_upscaler_pick_mode + frame_upscaler_fsr_render_size) regardless of the
# title's menu setting. NOTE: measured neutral-to-negative on the RTX 3050 for
# this scene (the frame is NOT pixel-bound), so it is OFF by default. Opt in
# with -Upscaler dlss|fsr [-UpscalerMode performance|balanced|quality|'ultra
# performance'].
$isSmallCard = $cardMb -gt 0 -and $cardMb -le 4500      # a 4 GB class card
if (-not $NoUpscale) {
    # Measured per card (opening cutscene, 1080p output): DLSS ultra
    # performance with the CNN preset E on the RTX 3050; FSR on the GTX 1650,
    # which has no DLSS. The frame is pixel-bound. "auto" = DLSS on RTX cards, FSR on every other card.
    if (-not $Upscaler) { $Upscaler = if ($opt['upscaler'] -ne 'auto') { $opt['upscaler'] } elseif ($rawName -match '\bRTX\b') { 'dlss' } else { 'fsr' } }
    if (-not $UpscalerMode) { $UpscalerMode = $opt['upscaler_mode'] }
    $env:VICECITY_UPSCALER = $Upscaler
    $env:VICECITY_UPSCALER_SCALE = $UpscalerMode
    if ($Upscaler -eq 'dlss') { $env:VICECITY_DLSS_PRESET = 'E' }
}

# The title's own detail settings lowered (they have no variable, so they are written to settings.ini; launcher\vc-detail.ps1):
#   -LowAssets on a 4 GB class card: the SmallCard set (less is asked to be streamed). Off by default: on the GTX 1650 full
#   settings ran at the same frame time with more detail (12-11).
#   -Detail Potato, or `detail = potato` in the preset: the Potato set (fewer and cheaper draws; not measured yet).
# Only keys left at `default` are changed, and put back when the set is not asked for.
$activeSets = @()
if ($isSmallCard -and $LowAssets) { $activeSets += 'SmallCard' }
if ($Detail -eq 'Potato' -or $opt['detail'] -eq 'potato') { $activeSets += 'Potato' }
if (-not $DryRun) { $null = Set-VcDetail $env:VICECITY_DATA_DIR $activeSets }          # a dry run changes nothing
if ($activeSets) { Write-Host ('detail sets: ' + ($activeSets -join ', ')) }
# -Profile: per-frame GPU time by what ran, printed to the log (needs the
# diagnostics build via -Exe). Read the "card's time by what ran" lines.
if ($Profile) { $env:VICECITY_CARD_TIMES = '1' }
$env:VICECITY_DS_TRIGGERS = '1'
$env:VICECITY_PROMPTS = 'auto'
$env:VICECITY_TRAINER = '1'
# The in-game performance screen at the start (launcher: gear > "Basic performance screen" / "Advanced performance screen"; in the game the ~ screen changes it
# small, full, off whatever was chosen here). Advanced = the full panel, Basic = the one-line panel; off when neither is ticked.
$perfAdvanced = ("$($cfg['perf_advanced'])" -eq 'yes'); $perfBasic = ("$($cfg['perf_basic'])" -eq 'yes')
if ($perfAdvanced) { $env:VICECITY_PERF_OVERLAY = 'full' } elseif ($perfBasic) { $env:VICECITY_PERF_OVERLAY = 'compact' }
if ($AdapterIndex -ge 0) { $env:VICECITY_ADAPTER_INDEX = $AdapterIndex.ToString() }
# Full screen (borderless) unless -Windowed, which puts the window on the right
# half. -Ultrawide renders at 2560x1080 in place of 1920x1080.
if (-not $Windowed) { $env:VICECITY_DISPLAY_MODE = 'borderless' }
if ($Ultrawide) { $env:VICECITY_RESOLUTION = '2560x1080' }
# AMER's tuned runtime defaults and the launch options (launcher: gear > Tools and launch options > Launch options; config\vicecity.ini): vc-tools.ps1 Get-VcLaunchEnvironment.
. (Join-Path $PSScriptRoot 'vc-tools.ps1')
try {
    $freeGb = [int]((Get-PSDrive -Name ($gameDir.Substring(0, 1)) -ErrorAction Stop).Free / 1GB)
    $ramGb = [int]((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB)
} catch { $freeGb = 20; $ramGb = 16 }
$hasRt = ($rawName -match 'RTX|Quadro RTX|Arc|RX\s*[6-9]\d{3}')      # hardware ray tracing: RTX, Arc, RDNA 2 or newer (a GTX 16xx has none)
# Which runtime runs this card (vc-tools.ps1 Get-VcRuntimeChoice). The pre-merge runtime gets none of AMER's launch recipe: its caches were made without it and a changed environment would make it compile everything again.
$legacyExe = Join-Path $bin 'legacy\vicecity.exe'
$runtime = Get-VcRuntimeChoice $cfg $rawName (Test-Path $legacyExe)
if ($runtime -ne 'legacy' -or $Exe) {
    $launchEnv = Get-VcLaunchEnvironment $cfg $cardMb ($rawName -match 'NVIDIA|GeForce|RTX|GTX') ([Environment]::ProcessorCount) $freeGb $ramGb ([bool]$Warmup) $hasRt
    foreach ($k in $launchEnv.Keys) { Set-Item "env:$k" $launchEnv[$k] }
    if ($launchEnv.Contains('VICECITY_DLSS_PRESET') -and $env:VICECITY_UPSCALER -eq 'dlss') { $env:VICECITY_DLSS_PRESET = $launchEnv['VICECITY_DLSS_PRESET'] }
}
if ("$($cfg['intro'])" -eq 'play') { $Intro = [switch]$true }
# -Set 'NAME=value;NAME=value': extra settings for one run (A/B measurements).
foreach ($pair in ($Set -split ';' | Where-Object { $_ })) {
    $name, $value = $pair -split '=', 2
    Set-Item "env:$($name.Trim())" $value
}
# GTX 16-series and other pre-DXR GPUs: run without hardware ray tracing
$env:VICECITY_ALLOW_NO_RT = '1'
# Optional: uncomment to enable MFGUnlocker (DLSS FG on RTX 30-series) or HDR10 output:
# $env:VICECITY_MFG_UNLOCKER = '1'
# $env:VICECITY_HDR = '1'

$logs = Join-Path $here 'logs'
New-Item -ItemType Directory -Force $env:VICECITY_CACHE_DIR, $env:VICECITY_DATA_DIR, $logs | Out-Null
$log = Join-Path $logs 'play.log'
Set-Location $here
$args_ = @('run', "`"$title`"", '--execute')
if ($SeriesS) { $args_ += @('--console', 'series-s') }
if ($opt['stream_budget'] -ne 'default') { $args_ += @('--stream-budget', $opt['stream_budget']) }
$args_ += '--'
if (-not $Intro) { $args_ += '-skipToIIS' }
Write-Host "game: $title, as an Xbox Series $(if ($SeriesS) { 'S' } else { 'X' })"
Write-Host "preset ${Preset}: $($opt['frame_rate']) frames a second, stream budget $($opt['stream_budget']), upscaler $($opt['upscaler'])"
Write-Host "cache: $($env:VICECITY_CACHE_DIR)"
Write-Host "upscaler: $(if ($env:VICECITY_UPSCALER) { "$($env:VICECITY_UPSCALER) $($env:VICECITY_UPSCALER_SCALE) (internal render below 1080p)" } else { 'off (native 1080p)' })"
Write-Host "log:  $log"
$exePath = if ($Exe) { $Exe } elseif ($runtime -eq 'legacy') { $legacyExe } else { Join-Path $bin 'vicecity.exe' }
if ($runtime -eq 'legacy' -and -not $Exe) { Write-Host "runtime: the pre-merge runtime (bin\legacy), because $cardName has no hardware ray tracing; the unified runtime does not run such a card stably yet (config\vicecity.ini: runtime = unified to try it)" -ForegroundColor Yellow }
# -DryRun: show where everything points (and whether it exists), start nothing.
if ($DryRun) {
    Write-Host ('{0,-20} {1}' -f 'runtime', $runtime)
    foreach ($row in @(@('program', $exePath), @('game', $title), @('cache (this card)', $env:VICECITY_CACHE_DIR), @('saves (this card)', $env:VICECITY_DATA_DIR), @('shader replacements', (Join-Path (Split-Path -Parent $exePath) 'shader-replace')), @('Agility runtime', (Join-Path (Split-Path -Parent $exePath) 'D3D12')), @('DLSS', $env:VICECITY_DLSS_PATH), @('FSR', $env:VICECITY_FSR_PATH), @('log', $log))) {
        '{0,-20} {1,-7} {2}' -f $row[0], $(if (Test-Path $row[1]) { 'found' } else { 'MISSING' }), $row[1]
    }
    'card                 ' + $cardName
    'recording            ' + (Get-VcRecordSettings).Mode
    'performance screen   ' + $(if ($env:VICECITY_PERF_OVERLAY) { $env:VICECITY_PERF_OVERLAY } else { 'off (~ in the game)' })
    exit 0
}
# Temporary 60 Hz (launch option): a display above 65 Hz is set to 60 Hz while the game runs and put back after (also if the launcher is closed meanwhile: this script waits for the game).
$hzWas = 0
if ("$($cfg['temp_60hz'])" -eq 'yes' -and -not $Warmup) { try { $hzWas = Set-VcTemporaryHz 60; if ($hzWas) { Write-Host "display: $hzWas Hz -> 60 Hz while the game runs" } } catch { Write-Warning ('60 Hz switch failed: ' + $_.Exception.Message) } }
$p = Start-Process -FilePath $exePath -ArgumentList $args_ -NoNewWindow -PassThru `
    -RedirectStandardOutput $log -RedirectStandardError "$log.err"
$null = $p.Handle
# Recording of this play session (the user's choice on the wizard's Recording page; never during -Warmup or a test that records itself).
$recProc = $null
if (-not $NoRecord -and -not $Warmup) {
    try {
        $rec = Get-VcRecordSettings
        if ($rec.Mode -ne 'off') {
            $recDir = if ($RecordTo) { $RecordTo } else { New-VcRecordFolder $rec.Dir $cardName }
            $recProc = Start-VcRecording $rec @(Get-VcCards $exePath) $recDir
            if ($recProc) { Write-Host ('recording ({0}) to {1}' -f $rec.Mode, $recDir) }
        }
    } catch { Write-Warning ('recording did not start: ' + $_.Exception.Message) }
}

# -Windowed: the game window on the right half, so a terminal stays visible.
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class Win {
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
    [DllImport("user32.dll")] public static extern int GetSystemMetrics(int nIndex);
}
"@
if ($Windowed) { try {
    # Wait for the game window to be created (up to 30 seconds).
    $hwnd = [IntPtr]::Zero
    for ($i = 0; $i -lt 120; $i++) {
        $hwnd = $p.MainWindowHandle
        if ($hwnd -ne [IntPtr]::Zero -and $hwnd -ne -1) { break }
        Start-Sleep -Milliseconds 250
    }
    if ($hwnd -ne [IntPtr]::Zero -and $hwnd -ne -1) {
        $sw = [Win]::GetSystemMetrics(0)
        $sh = [Win]::GetSystemMetrics(1)
        $w = [math]::Floor($sw / 2)
        $h = $sh
        [Win]::SetWindowPos($hwnd, [IntPtr]::Zero, $w, 0, $w, $h, 0x0000) | Out-Null
        Write-Host "Game window positioned on right half of screen."
    } else {
        Write-Warning "Game window not found; could not position."
    }
} catch { Write-Warning "Could not position game window: $_" } }

$p.WaitForExit()
if ($hzWas) { Restore-VcHz $hzWas; Write-Host "display: back to $hzWas Hz" }
Stop-VcRecording $recProc
Get-Content "$log.err" | Add-Content $log
Remove-Item -LiteralPath "$log.err"
if ($recProc -and $recDir) { Copy-Item -LiteralPath $log -Destination (Join-Path $recDir 'play.log') -Force -ErrorAction SilentlyContinue }   # the pictures and the game's log belong together: the log has the numbers
Write-Host "exit $($p.ExitCode)"
exit $p.ExitCode
