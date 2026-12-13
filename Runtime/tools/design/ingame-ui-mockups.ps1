# ingame-ui-mockups.ps1: DESIGN PICTURES of the in-game screens (F10 settings, F3 performance screen), drawn over a real frame of the game.
# They are the design spec for the Rust implementation (Plan.md section 6): look, layout, words. Nothing here runs in the game.
#   powershell -File tools\design\ingame-ui-mockups.ps1 [-Out <folder>]     writes the PNGs (default: Tests\AI\Recordings_Photos\ingame-ui-design)
# Needs backdrop.png (a 1920x1080 frame of the game) in the output folder.
param([string]$Out = '')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $PSScriptRoot))
if (-not $Out) { $Out = Join-Path $root 'Tests\AI\Recordings_Photos\ingame-ui-design' }
$backdrop = Join-Path $Out 'backdrop.png'
if (-not (Test-Path $backdrop)) { throw "no backdrop.png in $Out (cut a frame from a test video with ffmpeg)" }
function C([int]$r, [int]$g, [int]$b, [int]$a = 255) { [Drawing.Color]::FromArgb($a, $r, $g, $b) }
$cPanel = C 12 12 12 244; $cCard = C 30 30 30 255; $cCardHi = C 44 44 44 255; $cLine = C 66 66 66 255; $cAccent = C 252 175 23; $cAccentDim = C 176 122 16; $cOnAccent = C 12 12 12
$cText = C 240 240 240; $cDim = C 150 150 150; $cGood = C 70 200 130; $cWarn = C 236 104 52
function Br($c) { New-Object Drawing.SolidBrush $c }
function Rr([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $p = New-Object Drawing.Drawing2D.GraphicsPath; $d = [Math]::Min($r * 2, [Math]::Min($w, $h))
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90); $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90); $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90); $p.CloseFigure(); return $p
}
function FillRr($g, $c, $x, $y, $w, $h, $r = 10, $border = $null) {
    $p = Rr $x $y $w $h $r; $b = Br $c; $g.FillPath($b, $p); $b.Dispose()
    if ($border) { $pen = New-Object Drawing.Pen($border, 1.5); $g.DrawPath($pen, $p); $pen.Dispose() }; $p.Dispose()
}
$script:fonts = @{}
function Fnt($size, $bold = $false) { $k = "$size$bold"; if (-not $script:fonts[$k]) { $script:fonts[$k] = New-Object Drawing.Font('Segoe UI', $size, $(if ($bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }), [Drawing.GraphicsUnit]::Pixel) }; return $script:fonts[$k] }
function Txt($g, $s, $x, $y, $size = 20, $c = $cText, $bold = $false, $align = 'Near', $w = 0, $h = 0) {
    $b = Br $c; $sf = New-Object Drawing.StringFormat; $sf.Alignment = [Drawing.StringAlignment]::$align; $sf.LineAlignment = $(if ($h -gt 0) { [Drawing.StringAlignment]::Center } else { [Drawing.StringAlignment]::Near }); $sf.Trimming = 'EllipsisCharacter'; $sf.FormatFlags = 'NoWrap'
    $hh = $(if ($h -gt 0) { $h } else { $size * 1.6 }); $ww = $(if ($w -gt 0) { $w } else { 2000 }); $rect = New-Object Drawing.RectangleF([float]$x, [float]$y, [float]$ww, [float]$hh)
    $g.DrawString($s, (Fnt $size $bold), $b, $rect, $sf); $b.Dispose(); $sf.Dispose()
}
function Btn($g, $text, $x, $y, $w, $h, $sel = $false, $size = 20) {
    FillRr $g $(if ($sel) { $cAccent } else { $cCard }) $x $y $w $h ($h / 2) $(if ($sel) { C 255 205 90 } else { $cLine })
    Txt $g $text $x $y $size $(if ($sel) { $cOnAccent } else { $cText }) $sel 'Center' $w $h
}
function Seg($g, $items, $sel, $x, $y, $w, $h = 44) {
    $n = $items.Count; $iw = $w / $n
    FillRr $g $cCard $x $y $w $h ($h / 2) $cLine
    for ($i = 0; $i -lt $n; $i++) {
        if ($i -eq $sel) { FillRr $g $cAccent ($x + $i * $iw + 3) ($y + 3) ($iw - 6) ($h - 6) (($h - 6) / 2) }
        Txt $g $items[$i] ($x + $i * $iw) $y 19 $(if ($i -eq $sel) { $cOnAccent } else { $cText }) ($i -eq $sel) 'Center' $iw $h
    }
}
function Slider($g, $x, $y, $w, $v, $label) {
    FillRr $g $cCard $x ($y + 14) $w 8 4; FillRr $g $cAccent $x ($y + 14) ($w * $v) 8 4
    $b = Br (C 255 255 255); $g.FillEllipse($b, $x + $w * $v - 11, $y + 7, 22, 22); $b.Dispose()
    Txt $g $label ($x + $w + 18) ($y + 2) 20 $cText $true
}
function Window($g, $x, $y, $w, $h, $tabs, $activeTab, $subtitle) {
    # the panel hangs from a full-width black bar (like the Social Club menu): the bar is drawn over the panel's top edge
    FillRr $g $cPanel $x ($y - 40) $w ($h + 40) 28 $cLine
    $bar = Br (C 0 0 0 255); $g.FillRectangle($bar, 0, 0, 1920, 52); $bar.Dispose()
    $pen = New-Object Drawing.Pen((C 60 60 60), 1); $g.DrawLine($pen, 0, 52, 1920, 52); $pen.Dispose()
    Txt $g 'VICECITY' 28 13 22 $cAccent $true
    # tabs: small capitals centred in the bar, the active one yellow with an underline
    $tw = @(); $total = 0; foreach ($t in $tabs) { $wd = 40 + 14.5 * $t.Length; $tw += $wd; $total += $wd }
    $tx = (1920 - $total) / 2
    for ($i = 0; $i -lt $tabs.Count; $i++) {
        $label = $tabs[$i].ToUpper()
        Txt $g $label $tx 13 19 $(if ($i -eq $activeTab) { $cAccent } else { $cText }) ($i -eq $activeTab) 'Center' $tw[$i] 26
        if ($i -eq $activeTab) { $b = Br $cAccent; $g.FillRectangle($b, $tx + 18, 47, $tw[$i] - 36, 4); $b.Dispose() }
        $tx += $tw[$i]
    }
    # right side of the bar: the game is paused while this screen is open
    FillRr $g (C 30 24 8 255) 1560 11 200 30 15 (C 150 105 14)
    Txt $g 'GAME PAUSED' 1560 11 15 $cAccent $true 'Center' 200 30
    FillRr $g $cCard 1776 11 56 30 15 $cLine; Txt $g '~' 1776 11 18 $cText $true 'Center' 56 30
    # panel header: the name of the tab
    Txt $g $tabs[$activeTab] ($x + 36) ($y + 20) 32 $cText $true
    # footer
    Txt $g 'Open or close this screen with ~ (the key under Esc). The game is paused meanwhile.     Mouse: click     Keyboard: arrows, Enter     Gamepad: D-pad / stick, A = choose, B = back' ($x + 34) ($y + $h - 52) 16 $cDim $false 'Near'
    Btn $g 'Done' ($x + $w - 190) ($y + $h - 66) 150 44 $true
    Txt $g '[ ~ ]  to close' $x ($y + $h + 14) 19 (C 255 255 255 220) $false 'Center' $w 28
}function New-Canvas([bool]$dimIt = $true) { $bmp = New-Object Drawing.Bitmap 1920, 1080; $g = [Drawing.Graphics]::FromImage($bmp); $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'ClearTypeGridFit'; $bg = [Drawing.Image]::FromFile($backdrop); $g.DrawImage($bg, 0, 0, 1920, 1080); $bg.Dispose()
    if ($dimIt) { $dim = Br (C 0 0 0 110); $g.FillRectangle($dim, 0, 0, 1920, 1080); $dim.Dispose() }; return @($bmp, $g) }      # the settings screens dim the game; the overlays sit on the live picture (no dim)
function Save-Canvas($pair, $name) { $pair[1].Dispose(); $pair[0].Save((Join-Path $Out $name), [Drawing.Imaging.ImageFormat]::Png); $pair[0].Dispose(); "wrote $name" }
$tabs = @('Graphics', 'Controls')

# ============ F10 - tab 1: frame generation and upscaling (the ONLY live settings; everything else is in the launcher)
$pair = New-Canvas; $g = $pair[1]
$PX = 190; $PY = 56; $PW = 1540; $PH = 880
Window $g $PX $PY $PW $PH $tabs 0 ''
$lx = $PX + 40; $y = $PY + 112
function Row($label, $hint) { Txt $g $label $lx $script:y 22 $cText $true; Txt $g $hint ($lx + 340) ($script:y + 3) 16 $cDim; $script:y += 34 }
$script:y = $y
Txt $g 'Upscaling' $lx $script:y 26 $cAccent $true; $script:y += 46
Txt $g 'Upscaler' $lx ($script:y + 8) 22 $cText $true; Seg $g @('Off', 'DLSS', 'FSR', 'DittoSR') 1 ($lx + 300) $script:y 560; $script:y += 62
Txt $g 'Quality mode' $lx ($script:y + 8) 22 $cText $true; Seg $g @('Native', 'Quality', 'Balanced', 'Performance', 'Ultra perf.') 4 ($lx + 300) $script:y 760; $script:y += 62
Txt $g 'Sharpening' $lx ($script:y + 4) 22 $cText $true; Slider $g ($lx + 300) $script:y 560 0.4 '0.4'; $script:y += 62
Txt $g 'Frame generation' $lx $script:y 26 $cAccent $true; $script:y += 46
Txt $g 'Pictures per frame' $lx ($script:y + 8) 22 $cText $true; Seg $g @('Off', '2x', '3x', '4x', '5x', '6x') 0 ($lx + 300) $script:y 660; $script:y += 62
Txt $g 'Generator' $lx ($script:y + 8) 22 $cText $true; Seg $g @('DLSS', 'FSR', 'MVFG', 'Layer', 'Ditto') 1 ($lx + 300) $script:y 660; $script:y += 62
Txt $g 'Latency' $lx $script:y 26 $cAccent $true; $script:y += 46
Txt $g 'NVIDIA Reflex' $lx ($script:y + 8) 22 $cText $true; Seg $g @('Off', 'On', 'Boost') 0 ($lx + 300) $script:y 400; $script:y += 62
Txt $g 'Performance overlay' $lx $script:y 26 $cAccent $true; $script:y += 46
Txt $g 'Show on screen' $lx ($script:y + 8) 22 $cText $true; Seg $g @('Off', 'Basic', 'Advanced') 1 ($lx + 300) $script:y 480; Txt $g 'Basic = one line in the corner.  Advanced = the full screen.  F3 does nothing; this is the only place.' ($lx + 300) ($script:y + 52) 16 $cDim; $script:y += 62
# right card: what it means now
FillRr $g $cCard ($PX + $PW - 430) ($PY + 112) 390 380 14 $cLine
Txt $g 'Right now' ($PX + $PW - 404) ($PY + 130) 22 $cText $true
Txt $g 'Output   1920 x 1080' ($PX + $PW - 404) ($PY + 176) 19 $cText
Txt $g 'Renders  640 x 360  (ultra perf., DLSS)' ($PX + $PW - 404) ($PY + 206) 19 $cText
Txt $g 'Frame generation   off' ($PX + $PW - 404) ($PY + 236) 19 $cText
Txt $g 'Every change here works at once.' ($PX + $PW - 404) ($PY + 290) 17 $cAccent
Txt $g 'DLSS needs an RTX card; FSR works on' ($PX + $PW - 404) ($PY + 326) 16 $cDim; Txt $g 'every card.' ($PX + $PW - 404) ($PY + 348) 16 $cDim
FillRr $g (C 34 27 8) ($PX + $PW - 430) ($PY + 510) 390 130 22 (C 150 105 14)
Txt $g 'More options' ($PX + $PW - 404) ($PY + 526) 20 $cText $true
Txt $g 'Resolution, shadows, textures, ray tracing and' ($PX + $PW - 404) ($PY + 560) 16 $cText; Txt $g 'the rest are in the launcher:' ($PX + $PW - 404) ($PY + 582) 16 $cText; Txt $g 'Settings > Advanced settings.' ($PX + $PW - 404) ($PY + 604) 16 $cAccent $true
Save-Canvas $pair 'f10-1-graphics.png'

# ============ F10 - tab 2: Controls > Keyboard and mouse
$pair = New-Canvas; $g = $pair[1]
Window $g $PX $PY $PW $PH $tabs 1 ''
Seg $g @('Keyboard & mouse', 'Gamepad') 0 ($PX + 40) ($PY + 100) 440 46
Txt $g 'Profile' ($PX + 520) ($PY + 108) 20 $cDim; Seg $g @('Classic', 'Modern', 'Custom') 2 ($PX + 600) ($PY + 100) 400 46
Btn $g 'Reset' ($PX + 1030) ($PY + 100) 130 46 $false 19; Btn $g 'Import...' ($PX + 1172) ($PY + 100) 150 46 $false 19; Btn $g 'Export...' ($PX + 1334) ($PY + 100) 150 46 $false 19
$rows = @(@('Move forward', 'W', 'Up'), @('Move back', 'S', 'Down'), @('Move left', 'A', 'Left'), @('Move right', 'D', 'Right'), @('Sprint', 'Shift', '-'), @('Jump', 'Space', '-'), @('Crouch / cover', 'Ctrl', 'Q'), @('Interact', 'E', '-'), @('Reload', 'R', '-'), @('Weapon wheel', 'Tab', '-'), @('Aim', 'Mouse 2', 'Z'), @('Shoot', 'Mouse 1', 'X'))
Txt $g 'Action' ($PX + 52) ($PY + 170) 17 $cDim; Txt $g 'Main key' ($PX + 360) ($PY + 170) 17 $cDim; Txt $g 'Second key' ($PX + 540) ($PY + 170) 17 $cDim
$ry = $PY + 198
for ($i = 0; $i -lt $rows.Count; $i++) {
    $yy = $ry + $i * 50
    FillRr $g $cCard ($PX + 40) $yy 720 44 22
    Txt $g $rows[$i][0] ($PX + 60) $yy 20 $cText $false 'Near' 280 44
    if ($i -eq 5) { Btn $g 'Press a key...' ($PX + 340) ($yy + 4) 170 36 $true 18 } else { Btn $g $rows[$i][1] ($PX + 340) ($yy + 4) 170 36 $false 18 }
    Btn $g $(if ($rows[$i][2] -eq '-') { '' } else { $rows[$i][2] }) ($PX + 524) ($yy + 4) 170 36 $false 18
}
FillRr $g $cCard ($PX + 800) ($PY + 170) 700 330 14 $cLine
Txt $g 'Mouse' ($PX + 826) ($PY + 186) 22 $cAccent $true
Txt $g 'Sensitivity' ($PX + 826) ($PY + 232) 20 $cText; Slider $g ($PX + 1010) ($PY + 228) 340 0.45 '1.0'
Txt $g 'Aim sensitivity' ($PX + 826) ($PY + 282) 20 $cText; Slider $g ($PX + 1010) ($PY + 278) 340 0.5 '1.0'
Txt $g 'Invert Y axis' ($PX + 826) ($PY + 332) 20 $cText; Seg $g @('Off', 'On') 0 ($PX + 1010) ($PY + 322) 200 40
Txt $g 'Driving with the keyboard' ($PX + 826) ($PY + 382) 20 $cText; Seg $g @('Off', 'On') 1 ($PX + 1090) ($PY + 372) 200 40
Txt $g 'Up to two keys or mouse buttons per action.' ($PX + 826) ($PY + 440) 16 $cDim
FillRr $g (C 34 27 8) ($PX + 800) ($PY + 520) 700 118 22 (C 150 105 14)
Txt $g 'How to change a key' ($PX + 826) ($PY + 534) 20 $cText $true
Txt $g 'Click a key button, then press the new key. Esc cancels, Delete clears.' ($PX + 826) ($PY + 568) 17 $cText
Txt $g 'A change is saved at once to controls.ini (the file stays yours to edit).' ($PX + 826) ($PY + 594) 17 $cDim
Save-Canvas $pair 'f10-2-controls-keyboard.png'

# ============ F10 - tab 2b: Controls > Gamepad (a controller picture, every button rebindable)
$pair = New-Canvas; $g = $pair[1]
Window $g $PX $PY $PW $PH $tabs 1 ''
Seg $g @('Keyboard & mouse', 'Gamepad') 1 ($PX + 40) ($PY + 100) 440 46
Txt $g 'Pad layout' ($PX + 520) ($PY + 108) 20 $cDim; Seg $g @('Default', 'Southpaw', 'Custom') 2 ($PX + 640) ($PY + 100) 400 46
Btn $g 'Reset' ($PX + 1070) ($PY + 100) 130 46 $false 19; Btn $g 'Import...' ($PX + 1212) ($PY + 100) 150 46 $false 19; Btn $g 'Export...' ($PX + 1374) ($PY + 100) 120 46 $false 19
$cx = $PX + $PW / 2; $cy = $PY + 470
$pen = New-Object Drawing.Pen((C 200 205 218), 2.5); $pen.LineJoin = 'Round'
$body = @(@(-250, -20), @(-222, -84), @(-120, -100), @(120, -100), @(222, -84), @(250, -20), @(272, 96), @(236, 176), @(184, 182), @(132, 112), @(62, 76), @(-62, 76), @(-132, 112), @(-184, 182), @(-236, 176), @(-272, 96)) | ForEach-Object { New-Object Drawing.PointF(($cx + $_[0] * 1.15), ($cy + $_[1] * 1.15)) }
$fill = Br (C 255 255 255 14); $g.FillClosedCurve($fill, [Drawing.PointF[]]$body, 'Alternate', 0.5); $g.DrawClosedCurve($pen, [Drawing.PointF[]]$body, 0.5, 'Alternate'); $fill.Dispose()
function Circ($px, $py, $r, $fillc = $null) { $x0 = $cx + $px * 1.15 - $r; $y0 = $cy + $py * 1.15 - $r; if ($fillc) { $b = Br $fillc; $g.FillEllipse($b, $x0, $y0, 2 * $r, 2 * $r); $b.Dispose() }; $g.DrawEllipse($pen, $x0, $y0, 2 * $r, 2 * $r) }
Circ -120 -22 52; Circ -120 -22 30; Circ 62 62 52; Circ 62 62 30                       # sticks
$dp = New-Object Drawing.Drawing2D.GraphicsPath; $d0 = @(@(-8, -32), @(8, -32), @(8, -8), @(32, -8), @(32, 8), @(8, 8), @(8, 32), @(-8, 32), @(-8, 8), @(-32, 8), @(-32, -8), @(-8, -8)) | ForEach-Object { New-Object Drawing.PointF(($cx + (-62 + $_[0]) * 1.15), ($cy + (62 + $_[1]) * 1.15)) }; $dp.AddPolygon([Drawing.PointF[]]$d0); $g.DrawPath($pen, $dp)
$faces = @(@('Y', 130, -66, (C 240 200 60)), @('B', 178, -20, (C 230 70 70)), @('A', 130, 26, (C 70 200 110)), @('X', 82, -20, (C 70 140 240)))
foreach ($f in $faces) { Circ $f[1] $f[2] 21; Txt $g $f[0] ($cx + $f[1] * 1.15 - 21) ($cy + $f[2] * 1.15 - 21) 22 $f[3] $true 'Center' 42 42 }
Circ -34 -30 11; Circ 34 -30 11; Circ 0 -58 17 (C 255 255 255 40)                          # view, menu, guide
$bump = @(@(-225, -128, 130, 24), @(95, -128, 130, 24)); foreach ($b2 in $bump) { $p = Rr ($cx + $b2[0] * 1.15) ($cy + $b2[1] * 1.15) ($b2[2] * 1.15) ($b2[3] * 1.15) 10; $g.DrawPath($pen, $p) }
$trg = @(@(-205, -170, 100, 30), @(105, -170, 100, 30)); foreach ($t2 in $trg) { $p = Rr ($cx + $t2[0] * 1.15) ($cy + $t2[1] * 1.15) ($t2[2] * 1.15) ($t2[3] * 1.15) 14; $g.DrawPath($pen, $p) }
$lpen = New-Object Drawing.Pen((C 150 156 176), 1.6)
function Lbl($side, $ly, $ax, $ay, $name, $bind, $glyph, $hot = $false) {
    $bw = 350; $bh = 54; $bx = if ($side -eq 'L') { $PX + 36 } else { $PX + $PW - 36 - $bw }
    $pxs = $cx + $ax * 1.15; $pys = $cy + $ay * 1.15; $ex = if ($side -eq 'L') { $bx + $bw } else { $bx }; $ey = $ly + $bh / 2; $mx = if ($side -eq 'L') { $ex + 60 } else { $ex - 60 }
    $g.DrawLine($lpen, [float]$ex, [float]$ey, [float]$mx, [float]$ey); $g.DrawLine($lpen, [float]$mx, [float]$ey, [float]$pxs, [float]$pys)
    $b = Br (C 220 224 236); $g.FillEllipse($b, $pxs - 4, $pys - 4, 8, 8); $b.Dispose()
    FillRr $g $(if ($hot) { C 70 52 10 } else { $cCard }) $bx $ly $bw $bh 12 $(if ($hot) { $cAccent } else { $cLine })
    $gx = if ($side -eq 'L') { $bx + 12 } else { $bx + $bw - 12 - 34 }
    $b = Br (C 255 255 255 30); $g.FillEllipse($b, $gx, $ly + 10, 34, 34); $b.Dispose(); $gp = New-Object Drawing.Pen((C 210 214 226), 1.6); $g.DrawEllipse($gp, $gx, $ly + 10, 34, 34); $gp.Dispose()
    Txt $g $glyph $gx ($ly + 10) 16 $cText $true 'Center' 34 34
    $tx = if ($side -eq 'L') { $bx + 56 } else { $bx + 14 }
    Txt $g $name $tx ($ly + 4) 19 $cText $true 'Near' 190 28
    Txt $g $(if ($hot) { 'Press a key...' } else { $bind }) $tx ($ly + 28) 16 $(if ($hot) { $cAccent } else { $cDim }) $false 'Near' 190 24
    $kx = if ($side -eq 'L') { $bx + 252 } else { $bx + 214 - 50 + 50 }
    Btn $g $(if ($hot) { '...' } else { 'Change' }) $(if ($side -eq 'L') { $bx + 236 } else { $bx + 168 }) ($ly + 11) 96 32 $hot 16
}
Lbl 'L' ($PY + 190) -150 -150 'Aim' 'Mouse 2' 'LT'
Lbl 'L' ($PY + 256) -150 -122 'Weapon wheel' 'Tab' 'LB'
Lbl 'L' ($PY + 322) -140 -22 'Move' 'W A S D' 'L'
Lbl 'L' ($PY + 388) -140 -4 'Sprint (press stick)' 'Shift' 'L3' $true
Lbl 'L' ($PY + 454) -34 -30 'Map / view' 'M' 'VW'
Lbl 'L' ($PY + 520) -62 40 'D-pad up' 'Up, T' 'D+'
Lbl 'L' ($PY + 586) -86 62 'D-pad left' 'Left' 'D+'
Lbl 'L' ($PY + 652) -62 88 'D-pad down' 'Down' 'D+'
Lbl 'R' ($PY + 190) 150 -150 'Shoot' 'Mouse 1' 'RT'
Lbl 'R' ($PY + 256) 150 -122 'Take cover' 'Q, Mouse 3' 'RB'
Lbl 'R' ($PY + 322) 130 -66 'Interact' 'E' 'Y'
Lbl 'R' ($PY + 388) 178 -20 'Crouch' 'Ctrl' 'B'
Lbl 'R' ($PY + 454) 130 26 'Jump' 'Space' 'A'
Lbl 'R' ($PY + 520) 82 -20 'Reload' 'R' 'X'
Lbl 'R' ($PY + 586) 34 -30 'Pause menu' 'Esc' 'MN'
Lbl 'R' ($PY + 652) 62 62 'Look (stick)' 'Mouse' 'R'
Txt $g 'Click a label, then press the key, mouse button or pad button you want. Every pad button can be bound to anything.' ($PX + 40) ($PY + $PH - 108) 17 $cDim
Save-Canvas $pair 'f10-3-controls-gamepad.png'

# ============ Performance overlay (set in the ~ settings screen > Graphics > Performance overlay; F3 does nothing): BASIC and ADVANCED
$pair = New-Canvas $false; $g = $pair[1]
FillRr $g (C 0 0 0 255) 24 24 440 56 28 (C 150 105 14)
$b = Br $cGood; $g.FillEllipse($b, 46, 44, 16, 16); $b.Dispose()
Txt $g '30 fps' 76 30 26 $cText $true; Txt $g '33.3 ms' 192 34 21 $cText; Txt $g '1% low 31' 302 34 21 $cDim
Save-Canvas $pair 'overlay-1-basic.png'
$pair = New-Canvas $false; $g = $pair[1]; $g.ScaleTransform(0.74, 0.74)      # the advanced panel is smaller on screen
FillRr $g (C 0 0 0 255) 24 24 620 700 28 (C 150 105 14)
$b = Br $cGood; $g.FillEllipse($b, 52, 98, 16, 16); $b.Dispose(); Txt $g '30 fps' 80 90 40 $cText $true; Txt $g '33.3 ms per frame' 244 102 22 $cText; Txt $g '1% low 31   0.1% low 27   worst 41 ms' 80 144 18 $cDim
FillRr $g (C 10 10 10 255) 48 180 572 120 20 (C 52 52 52)
$rnd = New-Object Random 7; $gx = 60; for ($i = 0; $i -lt 69; $i++) { $v = 0.38 + $rnd.NextDouble() * 0.12; if ($i -eq 31) { $v = 0.86 }; $h2 = 96 * $v; $b = Br $(if ($v -gt 0.7) { $cWarn } else { $cAccent }); $g.FillRectangle($b, $gx, 292 - $h2, 6, $h2); $b.Dispose(); $gx += 8 }
Txt $g '33 ms' 556 184 14 $cDim 'Near'
function Meter($label, $val, $frac, $y, $col) { Txt $g $label 52 $y 19 $cText $true; Txt $g $val 360 $y 19 $cDim; FillRr $g (C 24 24 24 255) 52 ($y + 30) 564 14 7; FillRr $g $col 52 ($y + 30) (564 * $frac) 14 7 }
Meter 'Card' '5.1 of 5.9 GB' 0.86 322 $cAccent
Meter 'Streaming budget' '3.9 of 4.0 GB' 0.98 380 $cWarn
Meter 'System memory' '16.1 GB   commit 21 of 48 GB' 0.44 438 $cAccent
Meter 'CPU' '8.1 of 12 threads busy' 0.68 496 $cAccent
Txt $g 'Pipelines' 52 560 19 $cText $true; Txt $g '83,515 made   0 being made   0 waiting' 194 562 18 $cText
Txt $g 'Upscaler' 52 600 19 $cText $true; Txt $g 'DLSS ultra performance   960 x 540 to 1920 x 1080' 194 602 18 $cText
Txt $g 'Frame generation' 52 640 19 $cText $true; Txt $g 'off' 244 642 18 $cText
Txt $g 'Slowest part now: the card (frame is pixel-bound).' 52 682 18 $cWarn
Save-Canvas $pair 'overlay-2-advanced.png'
