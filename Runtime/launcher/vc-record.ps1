# vc-record.ps1: recording for the launcher (video or screenshots of the screen while the game runs). Dot-source it:
#   . "$PSScriptRoot\vc-record.ps1"        (needs vc-config.ps1 and vc-profiles.ps1 first)
# Used by: wizard.ps1 (the Recording page), start-game.ps1 (records a play session when record_mode is on) and tools\run-test.ps1
# (the AI's test runs record with the SAME settings, into Tests\AI instead of Tests\User).
#
# Settings live in config\vicecity.ini (written by the wizard; all optional):
#   record_enabled       yes | no                             the on/off switch (main window toggle); default no
#   record_mode          video | screenshots                  the chosen style, kept while recording is switched off (old files: off | video | screenshots)
#   record_gpu           auto | <card number as in the card list>   which card ENCODES the video (default auto)
#   record_fps           frames per second of the video       (default from the hardware scan)
#   record_width         width of the saved picture, height follows (1920, 1280, 960)
#   record_quality       encoder quality, lower = better and bigger (18-36)
#   record_screenshot_ms one screenshot every N milliseconds  (default from the hardware scan, lowest 17)
#   record_region        x,y,width,height of the screen part to record (default: the whole primary screen)
#   record_dir           where it is saved (default: Tests\User\Recordings_Photos in the workspace)
# The capture is ffmpeg's gdigrab (any Windows PC); the encoder is the video chip of a graphics card (NVIDIA NVENC, AMD AMF, Intel
# Quick Sync) so the game's own card is not slowed more than necessary, or the CPU (x264) when no chip works. A second card is
# preferred for encoding: it takes the load off the card that draws the game.

# ffmpeg.exe: on the PATH, in the program's bin\ffmpeg folder, or where winget puts it. $null when not found.
function Find-VcFfmpeg {
    $c = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $local = Join-Path $script:VcProgram 'bin\ffmpeg\ffmpeg.exe'
    if (Test-Path $local) { return $local }
    $wg = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
    if (Test-Path $wg) {
        $f = Get-ChildItem $wg -Recurse -Filter ffmpeg.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($f) { return $f.FullName }
    }
    return $null
}

# Which hardware encoder belongs to a card's maker.
function Get-VcEncoderFor([string]$Vendor) {
    switch ($Vendor) { 'NVIDIA' { 'h264_nvenc' } 'AMD' { 'h264_amf' } 'Intel' { 'h264_qsv' } default { '' } }
}

# The NVENC device number of a card: its place among the NVIDIA cards (ffmpeg is started with CUDA_DEVICE_ORDER=PCI_BUS_ID).
function Get-VcNvencIndex($Cards, $Card) {
    $nv = @($Cards | Where-Object { $_.Vendor -eq 'NVIDIA' })
    for ($i = 0; $i -lt $nv.Count; $i++) { if ($nv[$i].Index -eq $Card.Index -and $nv[$i].Name -eq $Card.Name) { return $i } }
    return 0
}

# Does this encoder really work on this PC (and this card)? A 3-frame test encode, about a second. $Probe can be replaced in tests.
function Test-VcEncoder([string]$Ffmpeg, [string]$Encoder, [int]$Device = 0) {
    if (-not $Ffmpeg -or -not $Encoder) { return $false }
    $a = @('-hide_banner', '-loglevel', 'error', '-f', 'lavfi', '-i', 'color=c=black:s=640x360:r=30', '-frames:v', '3', '-c:v', $Encoder)
    if ($Encoder -eq 'h264_nvenc') { $a += @('-gpu', "$Device") }
    $a += @('-pix_fmt', 'yuv420p', '-f', 'null', '-')
    $old = $env:CUDA_DEVICE_ORDER; $env:CUDA_DEVICE_ORDER = 'PCI_BUS_ID'
    try { & $Ffmpeg @a 2>$null | Out-Null; return ($LASTEXITCODE -eq 0) } catch { return $false } finally { $env:CUDA_DEVICE_ORDER = $old }
}

# Graphics chips that are NOT in the game's card list (built-in graphics, a card the game refuses) but still have a video encoder:
# they can record while the real card plays. Returns card-like objects with Index -1 ("encode only").
function Get-VcEncodeOnlyAdapters($Cards) {
    $out = @()
    foreach ($g in Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue) {
        if ($g.Name -match 'Microsoft Basic|Remote|Virtual|Parsec|Meta|Citrix') { continue }
        if (@($Cards | Where-Object { $_.Name -eq $g.Name }).Count) { continue }
        $c = New-VcCard -1 $g.Name 0 ''
        if ($c.Vendor -eq 'NVIDIA') { continue }   # its NVENC device number can not be known here: only used when it is in the game's card list        if (Get-VcEncoderFor $c.Vendor) { $out += $c }
    }
    return $out
}

# THE HARDWARE SCAN: which settings suit this PC. Pure apart from the probe, so tests give it made-up PCs.
#   $Cards          from Get-VcCards          $GameCard  the card that draws the game (Index)      $Threads  CPU threads (Get-VcCpu)
#   $Ffmpeg         path or $null             $Probe     scriptblock { param($encoder, $device) bool } (default: Test-VcEncoder)
# Returns: Mode, Encoder, EncodeCard (card name, '' for the CPU), EncodeGpu ('auto' or the card Index), Fps, Width, Quality, ScreenshotMs,
# Overhead (low: another card encodes | medium: the game's card encodes | high: the CPU encodes), Reason (one sentence for the user).
function Get-VcRecordAdvice($Cards, [int]$GameCard, [int]$Threads, [string]$Ffmpeg, [scriptblock]$Probe = $null, $EncodeOnly = @()) {
    if (-not $Probe) { $Probe = { param($e, $d) Test-VcEncoder $Ffmpeg $e $d } }
    $r = [ordered]@{ Mode = 'off'; Encoder = ''; EncodeCard = ''; EncodeGpu = 'auto'; Fps = 30; Width = 1280; Quality = 28; ScreenshotMs = 1000; Overhead = 'high'; Reason = '' }
    if (-not $Ffmpeg) {
        $r.Reason = 'ffmpeg was not found, so recording is off. Install it once with: winget install Gyan.FFmpeg  (then scan again).'
        return [pscustomobject]$r
    }
    $cards = @($Cards)
    # candidates: every card except the game's first (it keeps all its power for the game), then the game's own card
    $others = @(@($cards | Where-Object { $_.Index -ne $GameCard }) + @($EncodeOnly))
    $own = @($cards | Where-Object { $_.Index -eq $GameCard })
    $picked = $null; $over = 'high'
    foreach ($pair in @(@($others, 'low'), @($own, 'medium'))) {
        foreach ($c in $pair[0]) {
            $enc = Get-VcEncoderFor $c.Vendor
            if (-not $enc) { continue }
            $dev = if ($enc -eq 'h264_nvenc') { Get-VcNvencIndex $cards $c } else { 0 }
            if (& $Probe $enc $dev) { $picked = $c; $r.Encoder = $enc; $over = $pair[1]; break }
        }
        if ($picked) { break }
    }
    $r.Overhead = $over
    if ($picked) { $r.EncodeCard = $picked.Name; $r.EncodeGpu = $(if ($picked.Index -ge 0) { [string]$picked.Index } else { 'auto' }) }
    $gameMb = if ($own) { [int64]$own[0].Mb } else { 0 }
    switch ($over) {
        'low' {
            $r.Mode = 'video'; $r.Fps = 30; $r.Width = 1920; $r.Quality = 24; $r.ScreenshotMs = 100
            $r.Reason = "Video, 30 frames a second, 1920 wide, encoded by $($picked.Name): a second card does the work, the game's card is not slowed."
        }
        'medium' {
            # only the game's own card can encode: video would take its power. A screenshot every second is enough to see a bug,
            # and the game's log (saved next to the pictures) carries the numbers. Video stays a choice on the Recording page.
            $r.Mode = 'screenshots'; $r.Width = 1280; $r.Quality = 28; $r.ScreenshotMs = 1000; $r.Fps = 20
            $r.Reason = "One screenshot a second plus the game's log: there is no second graphics chip to encode video, and video on the card that draws the game would slow it. (You can still choose Video here.)"
        }
        default {
            $r.Encoder = 'libx264'; $r.EncodeCard = ''; $r.EncodeGpu = 'auto'
            if ($Threads -ge 12) { $r.Mode = 'video'; $r.Fps = 20; $r.Width = 1280; $r.Quality = 30; $r.ScreenshotMs = 500; $r.Reason = 'No graphics card video chip works, so the CPU encodes: video, 20 frames a second, 1280 wide. The game may lose some speed.' }
            elseif ($Threads -ge 8) { $r.Mode = 'video'; $r.Fps = 15; $r.Width = 960; $r.Quality = 32; $r.ScreenshotMs = 1000; $r.Reason = 'No graphics card video chip works and the CPU is mid-sized: video, 15 frames a second, 960 wide.' }
            else { $r.Mode = 'screenshots'; $r.Fps = 10; $r.Width = 960; $r.Quality = 32; $r.ScreenshotMs = 2000; $r.Reason = 'No graphics card video chip works and the CPU is small: one screenshot every 2 seconds costs far less than video.' }
        }
    }
    return [pscustomobject]$r
}

# The saved settings (config\vicecity.ini), defaults filled in. Mode off when the user never turned recording on.
function Get-VcRecordSettings {
    $c = Get-VcConfig
    function Num($v, $d) { if ("$v" -match '^\d+$') { [int]$v } else { $d } }
    $style = if ("$($c['record_mode'])" -in 'video', 'screenshots') { "$($c['record_mode'])" } else { '' }
    $enabled = if ($c.Contains('record_enabled')) { "$($c['record_enabled'])" -eq 'yes' } else { [bool]$style }     # an old file with only record_mode video|screenshots counts as on
    $mode = if ($enabled -and $style) { $style } else { 'off' }
    $workspace = Split-Path -Parent $script:VcProgram
    $dir = if ($c['record_dir']) { [string]$c['record_dir'] } else { Join-Path $workspace 'Tests\User\Recordings_Photos' }
    [pscustomobject]@{
        Mode = $mode; Style = $style; Enabled = ($mode -ne 'off'); Gpu = $(if ($c['record_gpu']) { [string]$c['record_gpu'] } else { 'auto' })
        Fps = (Num $c['record_fps'] 30); Width = (Num $c['record_width'] 1280); Quality = (Num $c['record_quality'] 28)
        ScreenshotMs = (Num $c['record_screenshot_ms'] 1000); Region = [string]$c['record_region']; Dir = $dir; Encoder = [string]$c['record_encoder']
    }
}
function Save-VcRecordSettings($S) {
    if ($S.Mode -in 'video', 'screenshots') { Set-VcConfigValue record_mode $S.Mode }       # "off" only switches it off: the style stays
    Set-VcConfigValue record_enabled $(if ($S.Mode -in 'video', 'screenshots') { 'yes' } else { 'no' })
    Set-VcConfigValue record_gpu ([string]$S.Gpu)
    Set-VcConfigValue record_fps ([string]$S.Fps)
    Set-VcConfigValue record_width ([string]$S.Width)
    Set-VcConfigValue record_quality ([string]$S.Quality)
    Set-VcConfigValue record_screenshot_ms ([string]$S.ScreenshotMs)
    if ($S.Encoder) { Set-VcConfigValue record_encoder ([string]$S.Encoder) }
}

# The main window's Record toggle. Switching ON uses the saved style; with none saved the hardware scan picks one (and saves it).
# Returns @{ Ok; Message; Mode }. Switching OFF never loses the settings.
function Set-VcRecordEnabled([bool]$On, $Cards, [int]$GameCard = 0) {
    $s = Get-VcRecordSettings
    if (-not $On) { Set-VcConfigValue record_enabled 'no'; return @{ Ok = $true; Message = 'Recording is off.'; Mode = 'off' } }
    if ($s.Style) { Set-VcConfigValue record_enabled 'yes'; return @{ Ok = $true; Message = "Recording is on ($($s.Style))."; Mode = $s.Style } }
    $ff = Find-VcFfmpeg
    $a = Get-VcRecordAdvice $Cards $GameCard (Get-VcCpu).Threads $ff $null @(Get-VcEncodeOnlyAdapters $Cards)
    if ($a.Mode -eq 'off') { return @{ Ok = $false; Message = $a.Reason; Mode = 'off' } }
    Save-VcRecordSettings ([pscustomobject]@{ Mode = $a.Mode; Gpu = $a.EncodeGpu; Fps = $a.Fps; Width = $a.Width; Quality = $a.Quality; ScreenshotMs = $a.ScreenshotMs; Encoder = $a.Encoder })
    return @{ Ok = $true; Message = "Recording is on ($($a.Mode)): $($a.Reason)"; Mode = $a.Mode }
}

# Settings for a run of the AI''s tests: the user's saved settings when recording is on, else the hardware scan, so a test always
# records and always with the preset the user would get. Returns the same shape as Get-VcRecordSettings (Mode never off).
function Get-VcTestRecordSettings([int]$GameCard, $Cards = $null) {
    $s = Get-VcRecordSettings
    if ($s.Mode -ne 'off') { return $s }
    if (-not $Cards) { $Cards = @(Get-VcCards (Join-Path $script:VcProgram 'bin\vicecity.exe')) }
    $ff = Find-VcFfmpeg
    $a = Get-VcRecordAdvice $Cards $GameCard (Get-VcCpu).Threads $ff $null @(Get-VcEncodeOnlyAdapters $Cards)
    $s.Mode = if ($a.Mode -eq 'off') { 'off' } else { $a.Mode }
    $s.Gpu = $a.EncodeGpu; $s.Fps = $a.Fps; $s.Width = $a.Width; $s.Quality = $a.Quality; $s.ScreenshotMs = $a.ScreenshotMs; $s.Encoder = $a.Encoder
    return $s
}

# The ffmpeg command line for a recording. Pure (tests read it). $Out is a folder: video.mkv or shot_000001.jpg ... go into it.
function New-VcRecordArgs($S, $Cards, [string]$Ffmpeg, [string]$Out) {
    $a = @('-hide_banner', '-loglevel', 'error', '-f', 'gdigrab', '-draw_mouse', '0')
    $rate = if ($S.Mode -eq 'screenshots') { [math]::Round(1000.0 / [math]::Max(17, $S.ScreenshotMs), 3) } else { $S.Fps }
    $a += @('-framerate', "$rate")
    if ($S.Region -match '^(\d+),(\d+),(\d+),(\d+)$') { $a += @('-offset_x', $Matches[1], '-offset_y', $Matches[2], '-video_size', "$($Matches[3])x$($Matches[4])") }
    $a += @('-i', 'desktop', '-vf', "scale=$($S.Width):-2")
    if ($S.Mode -eq 'screenshots') {
        $a += @('-q:v', '4', '-y', (Join-Path $Out 'shot_%06d.jpg'))
        return $a
    }
    $enc = if ($S.Encoder) { $S.Encoder } else { 'libx264' }
    $card = $null
    if ("$($S.Gpu)" -match '^\d+$') { $card = @($Cards | Where-Object { $_.Index -eq [int]$S.Gpu }) | Select-Object -First 1 }
    $a += @('-c:v', $enc)
    switch ($enc) {
        'h264_nvenc' { $dev = if ($card) { Get-VcNvencIndex $Cards $card } else { 0 }; $a += @('-gpu', "$dev", '-preset', 'p1', '-cq', "$($S.Quality)") }
        'h264_amf' { $a += @('-quality', 'speed', '-rc', 'cqp', '-qp_i', "$($S.Quality)", '-qp_p', "$($S.Quality)") }
        'h264_qsv' { $a += @('-preset', 'veryfast', '-global_quality', "$($S.Quality)") }
        default { $a += @('-preset', 'ultrafast', '-crf', "$($S.Quality)") }
    }
    $a += @('-pix_fmt', 'yuv420p', '-y', (Join-Path $Out 'video.mkv'))
    return $a
}

# Start recording into folder $Out (made if missing). Returns the ffmpeg process (stdin open: Stop-VcRecording ends it cleanly) or $null.
function Start-VcRecording($S, $Cards, [string]$Out) {
    if ($S.Mode -eq 'off') { return $null }
    $ff = Find-VcFfmpeg
    if (-not $ff) { Write-Host 'recording: ffmpeg not found, not recording' -ForegroundColor Yellow; return $null }
    New-Item -ItemType Directory -Force $Out | Out-Null
    $psi = New-Object Diagnostics.ProcessStartInfo $ff
    $psi.Arguments = (New-VcRecordArgs $S $Cards $ff $Out | ForEach-Object { if ($_ -match '\s|[%]') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $psi.UseShellExecute = $false; $psi.RedirectStandardInput = $true; $psi.CreateNoWindow = $true
    $psi.EnvironmentVariables['CUDA_DEVICE_ORDER'] = 'PCI_BUS_ID'
    return [Diagnostics.Process]::Start($psi)
}
function Stop-VcRecording($Proc) {
    if (-not $Proc) { return }
    try { if (-not $Proc.HasExited) { $Proc.StandardInput.WriteLine('q'); if (-not $Proc.WaitForExit(15000)) { $Proc.Kill() } } } catch { try { $Proc.Kill() } catch {} }
}
# The folder name of one recording: date and time, plus a label (the profile).
function New-VcRecordFolder([string]$Root, [string]$Label) {
    $n = (Get-Date -Format 'yyyy-MM-dd HH-mm-ss'); if ($Label) { $n += ' ' + ($Label -replace '[\\/:*?"<>|]', '_') }
    Join-Path $Root $n
}
