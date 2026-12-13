# test-record.ps1: tests of launcher\vc-record.ps1 (the recording settings, the hardware scan, the ffmpeg command lines)
#   tools\test-record.ps1            logic tests with made-up PCs, then (if ffmpeg is installed) a real 2-second capture of the screen
#   tools\test-record.ps1 -NoCapture logic tests only
# Prints PASS/FAIL lines and "<n> failure(s)". Nothing is written outside a temporary folder; config\vicecity.ini is saved and restored.
param([switch]$NoCapture)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot
. (Join-Path $here 'launcher\vc-config.ps1')
. (Join-Path $here 'launcher\vc-profiles.ps1')
. (Join-Path $here 'launcher\vc-record.ps1')
$fail = 0
function Check([string]$Name, $Got, $Want) { if ("$Got" -eq "$Want") { "PASS  $Name" } else { "FAIL  $Name : got [$Got] want [$Want]"; $script:fail++ } }
$ff = 'C:\fake\ffmpeg.exe'
$c3050 = New-VcCard 0 'NVIDIA GeForce RTX 3050' 6144 '0x10de'
$c1650 = New-VcCard 1 'NVIDIA GeForce GTX 1650' 4096 '0x10de'
$rx = New-VcCard 0 'AMD Radeon RX 6700 XT' 12288 '0x1002'
$allOk = { param($e, $d) $true }
$noneOk = { param($e, $d) $false }

# ---- the hardware scan
$a = Get-VcRecordAdvice @($c3050, $c1650) 0 12 $ff $allOk
Check 'two cards: video, encoded by the OTHER card' "$($a.Mode)|$($a.EncodeCard)|$($a.Overhead)" 'video|NVIDIA GeForce GTX 1650|low'
Check 'two cards: 30 fps, 1920 wide' "$($a.Fps)|$($a.Width)" '30|1920'
$a = Get-VcRecordAdvice @($c3050, $c1650) 1 12 $ff $allOk
Check 'game on the 1650: the 3050 encodes' $a.EncodeCard 'NVIDIA GeForce RTX 3050'
$a = Get-VcRecordAdvice @($c3050) 0 12 $ff $allOk
Check 'one card only: screenshots every second plus the log, not video on the game''s own card' "$($a.Mode)|$($a.Overhead)|$($a.ScreenshotMs)|$($a.Width)" 'screenshots|medium|1000|1280'
Check 'one card only: the reason says why' ($a.Reason -match 'log' -and $a.Reason -match 'no second graphics chip') $true
$a = Get-VcRecordAdvice @($c1650) 1 12 $ff $allOk
Check 'one 4 GB card: the same, screenshots' $a.Mode 'screenshots'
$igpu = New-VcCard -1 'Intel(R) UHD Graphics 770' 0 ''
$a = Get-VcRecordAdvice @($c3050) 0 12 $ff $allOk @($igpu)
Check 'one card plus built-in graphics: video on the built-in chip (Quick Sync), low overhead' "$($a.Mode)|$($a.Encoder)|$($a.EncodeCard)|$($a.EncodeGpu)|$($a.Overhead)" 'video|h264_qsv|Intel(R) UHD Graphics 770|auto|low'
$vq = (New-VcRecordArgs ([pscustomobject]@{ Mode = 'video'; Gpu = 'auto'; Fps = 30; Width = 1920; Quality = 24; ScreenshotMs = 100; Region = ''; Encoder = 'h264_qsv' }) @($c3050) $ff 'C:\out') -join ' '
Check 'Quick Sync command line' ($vq -match 'h264_qsv -preset veryfast -global_quality 24') $true
$a = Get-VcRecordAdvice @($c3050, $c1650) 0 12 $ff $allOk @($igpu)
Check 'two real cards plus built-in graphics: the other REAL card is preferred over the built-in chip' $a.EncodeCard 'NVIDIA GeForce GTX 1650'
$a = Get-VcRecordAdvice @($c3050) 0 12 $ff { param($e, $d) $e -ne 'h264_nvenc' } @($igpu)
Check 'the built-in chip is used when the game card cannot encode' $a.Encoder 'h264_qsv'
$a = Get-VcRecordAdvice @($rx) 0 12 $ff $allOk
Check 'AMD card: AMF encoder' $a.Encoder 'h264_amf'
$a = Get-VcRecordAdvice @($c3050) 0 12 $ff $noneOk
Check 'no chip works, 12 threads: CPU video 20 fps' "$($a.Mode)|$($a.Encoder)|$($a.Fps)" 'video|libx264|20'
$a = Get-VcRecordAdvice @($c3050) 0 8 $ff $noneOk
Check 'no chip works, 8 threads: CPU video 15 fps, 960' "$($a.Mode)|$($a.Fps)|$($a.Width)" 'video|15|960'
$a = Get-VcRecordAdvice @($c3050) 0 6 $ff $noneOk
Check 'no chip works, 6 threads: screenshots every 2 s' "$($a.Mode)|$($a.ScreenshotMs)" 'screenshots|2000'
$a = Get-VcRecordAdvice @($c3050, $c1650) 0 12 $null
Check 'no ffmpeg: recording off, says how to install it' "$($a.Mode)|$($a.Reason -match 'winget install')" 'off|True'
$one = { param($e, $d) $d -eq 0 }
$a = Get-VcRecordAdvice @($c3050, $c1650) 0 12 $ff $one
Check 'other card fails its probe: falls back to the game card' "$($a.EncodeCard)|$($a.Overhead)" 'NVIDIA GeForce RTX 3050|medium'

# ---- the command lines
$s = [pscustomobject]@{ Mode = 'video'; Gpu = '1'; Fps = 30; Width = 1280; Quality = 24; ScreenshotMs = 1000; Region = ''; Encoder = 'h264_nvenc' }
$v = (New-VcRecordArgs $s @($c3050, $c1650) $ff 'C:\out') -join ' '
Check 'video: NVENC on device 1 (the 1650), 30 fps, cq 24, video.mkv' ($v -match '-framerate 30' -and $v -match '-gpu 1' -and $v -match '-cq 24' -and $v -match 'video\.mkv' -and $v -match 'scale=1280:-2') $true
$s2 = $s.PSObject.Copy(); $s2.Region = '320,0,1920,1080'
$v = (New-VcRecordArgs $s2 @($c3050, $c1650) $ff 'C:\out') -join ' '
Check 'region becomes offset and size' ($v -match '-offset_x 320 -offset_y 0 -video_size 1920x1080') $true
$s3 = $s.PSObject.Copy(); $s3.Mode = 'screenshots'; $s3.ScreenshotMs = 100
$v = (New-VcRecordArgs $s3 @($c3050) $ff 'C:\out') -join ' '
Check 'screenshots every 100 ms = 10 per second, jpg files' ($v -match '-framerate 10 ' -and $v -match 'shot_%06d\.jpg' -and $v -notmatch 'nvenc') $true
$s3.ScreenshotMs = 1
$v = (New-VcRecordArgs $s3 @($c3050) $ff 'C:\out') -join ' '
Check 'one millisecond is held at the 17 ms floor (about 59 per second)' ($v -match '-framerate 58\.824') $true
$s4 = $s.PSObject.Copy(); $s4.Encoder = 'libx264'; $s4.Gpu = 'auto'
$v = (New-VcRecordArgs $s4 @($c3050) $ff 'C:\out') -join ' '
Check 'CPU encoder: x264 ultrafast with crf' ($v -match 'libx264 -preset ultrafast -crf 24') $true
$s5 = $s.PSObject.Copy(); $s5.Encoder = 'h264_amf'; $s5.Gpu = '0'
$v = (New-VcRecordArgs $s5 @($rx) $ff 'C:\out') -join ' '
Check 'AMD: AMF with qp' ($v -match 'h264_amf -quality speed -rc cqp -qp_i 24') $true
Check 'off mode starts nothing' ($null -eq (Start-VcRecording ([pscustomobject]@{ Mode = 'off' }) @() 'C:\nowhere')) $true
Check 'folder name has date, time and label' ((New-VcRecordFolder 'C:\r' 'My profile') -match '^C:\\r\\\d{4}-\d\d-\d\d \d\d-\d\d-\d\d My profile$') $true

# ---- the saved settings (the real ini is backed up and put back)
$ini = $script:VcIni; $had = Test-Path $ini; $bak = if ($had) { Get-Content $ini } else { $null }
try {
    if ($had) { Remove-Item $ini }
    Check 'nothing saved: mode off, default folder is Tests\User\Recordings_Photos' ((Get-VcRecordSettings).Mode + '|' + ((Get-VcRecordSettings).Dir -match 'Tests\\User\\Recordings_Photos$')) 'off|True'
    Save-VcRecordSettings ([pscustomobject]@{ Mode = 'screenshots'; Gpu = '1'; Fps = 20; Width = 960; Quality = 30; ScreenshotMs = 250; Encoder = 'h264_nvenc' })
    $r = Get-VcRecordSettings
    Check 'saved settings read back' "$($r.Mode)|$($r.Gpu)|$($r.Fps)|$($r.Width)|$($r.Quality)|$($r.ScreenshotMs)|$($r.Encoder)" 'screenshots|1|20|960|30|250|h264_nvenc'
    Check 'a saved setting is used by a test run' (Get-VcTestRecordSettings 0 @($c3050, $c1650)).Mode 'screenshots'
    # the main window's toggle: off keeps the style, on brings it back
    $null = Set-VcRecordEnabled $false @($c3050)
    $r1 = Get-VcRecordSettings
    Check 'toggle OFF: recording is off but the chosen style is kept' "$($r1.Mode)|$($r1.Style)|$($r1.Enabled)" 'off|screenshots|False'
    $x = Set-VcRecordEnabled $true @($c3050)
    $r2 = Get-VcRecordSettings
    Check 'toggle ON: the saved style comes back, with its settings' "$($x.Ok)|$($r2.Mode)|$($r2.Fps)|$($r2.ScreenshotMs)" 'True|screenshots|20|250'
    Remove-Item $ini -ErrorAction SilentlyContinue
    $x = Set-VcRecordEnabled $true @($c3050, $c1650) 0
    $r3 = Get-VcRecordSettings
    Check 'toggle ON with nothing saved: the hardware scan picks and saves a style (or says why not)' ($(if (Find-VcFfmpeg) { $x.Ok -and $r3.Mode -in 'video', 'screenshots' } else { (-not $x.Ok) -and $x.Message -match 'ffmpeg' })) $true
    Remove-Item $ini -ErrorAction SilentlyContinue
    Set-VcConfigValue record_mode 'video'
    Check 'an OLD ini with only record_mode = video counts as recording on' (Get-VcRecordSettings).Mode 'video'
    Save-VcRecordSettings ([pscustomobject]@{ Mode = 'off'; Gpu = 'auto'; Fps = 30; Width = 1280; Quality = 28; ScreenshotMs = 1000; Encoder = '' })
    $t = Get-VcTestRecordSettings 0 @($c3050, $c1650)
    Check 'recording off for the user: a test run still records (hardware scan preset)' ($t.Mode -ne 'off' -or -not (Find-VcFfmpeg)) $true
} finally {
    if ($had) { $bak | Set-Content $ini -Encoding UTF8 } elseif (Test-Path $ini) { Remove-Item $ini }
}

# ---- a real capture
if (-not $NoCapture -and (Find-VcFfmpeg)) {
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('vc-record-test-' + [guid]::NewGuid().ToString('N'))
    try {
        $cards = @(Get-VcCards (Join-Path $here 'bin\vicecity.exe'))
        $sv = [pscustomobject]@{ Mode = 'screenshots'; Gpu = 'auto'; Fps = 10; Width = 640; Quality = 30; ScreenshotMs = 250; Region = ''; Encoder = '' }
        $p = Start-VcRecording $sv $cards "$tmp\shots"; Start-Sleep 2; Stop-VcRecording $p
        $n = @(Get-ChildItem "$tmp\shots" -Filter shot_*.jpg -ErrorAction SilentlyContinue).Count
        Check "real screenshots every 250 ms for 2 s gave 3 or more pictures ($n)" ($n -ge 3) $true
        $adv = Get-VcRecordAdvice $cards 0 (Get-VcCpu).Threads (Find-VcFfmpeg)
        "      scan of THIS PC: $($adv.Mode), $($adv.Encoder) on '$($adv.EncodeCard)', $($adv.Fps) fps, $($adv.Width) wide, overhead $($adv.Overhead)"
        $vs = [pscustomobject]@{ Mode = 'video'; Gpu = $adv.EncodeGpu; Fps = 15; Width = 640; Quality = 30; ScreenshotMs = 1000; Region = ''; Encoder = $adv.Encoder }
        $p = Start-VcRecording $vs $cards "$tmp\video"; Start-Sleep 3; Stop-VcRecording $p
        $f = Get-Item "$tmp\video\video.mkv" -ErrorAction SilentlyContinue
        Check "real video with the scanned encoder ($($adv.Encoder)) made a file" ($f -and $f.Length -gt 1000) $true
    } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
} else { 'SKIP  real capture (no ffmpeg or -NoCapture)' }
"$fail failure(s)"
if ($fail) { exit 1 }
