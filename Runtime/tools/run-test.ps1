# run-test.ps1: one test run, boot to close, recorded; the same route every time.
#   run-test.ps1 -Name base                     RTX 3050 (encodes on the 1650)
#   run-test.ps1 -Name b50 -Gpu 1               GTX 1650 (encodes on the 3050)
#   run-test.ps1 -Name old -Old <package folder>  an OLDER package (bin\launch.ps1, logs\play.log: LARP v1.1.6 'Larp Runtime') on the same route, to compare speed.
#                                               The old package's game-dir.txt must point at the game; its game window is closed at the end.
#   run-test.ps1 -Name x -TestSet "VICECITY_PERF_OVERLAY=full","VICECITY_X=1"   extra VICECITY_* settings for this run (passed through start-game -Set)
#   run-test.ps1 -Name x -Shots 75,90        short run: the scripted boot to the world, then window pictures (window-75.png, ...) at those seconds; no route, ends 3 s after the last
#   run-test.ps1 -Name x -NoInput [-Seconds 100]  NO key, click or focus change: the game is started, watched through play.log, and its window is photographed
#                                               (PrintWindow, window-30.png, -60, -90) - for when the PC is in use. The normal route sends keys ONLY while the game window
#                                               is in front (Focus clicks only after Windows really brought it forward); after 3 refusals in a row the run aborts.
# Output: Tests\AI\Recordings_Photos\<name>\ (video.mkv, play.log, sheet.png: one frame / 6 s) and
# Tests\AI\Logs_Notes\<name>.log.
param([string]$Name='run', [int]$Gpu=0, [string]$Extra='', [switch]$NoVideo, [string]$Old='', [switch]$Menu, [switch]$NoInput, [int]$Seconds=100, [switch]$Keys, [string[]]$TestSet=@(), [int[]]$Shots=@())
$tools=$PSScriptRoot                                  # ...\Runtime\tools
$r=Split-Path -Parent $PSScriptRoot; $runtime=Split-Path -Parent $r   # $r = the program folder, $runtime = the workspace root (holds Tests\)
$out=Join-Path $runtime "Tests\AI\Recordings_Photos\$Name"; New-Item -ItemType Directory -Force $out | Out-Null
. "$tools\send-input.ps1"
. "$tools\route-script.ps1"
# Default: the game plays a SCRIPT of pad steps itself (VICECITY_INPUT_SCRIPT): no focus, no key, no click; the PC stays free. -Keys: the old keyboard route
# (sent only while the game window is in front). -NoInput: nothing is pressed at all.
$useScript = (-not $NoInput) -and (-not $Keys)
if ($NoInput -or $useScript) { $script:VcNoInput = $true }
if ($useScript) { $env:VICECITY_INPUT_SCRIPT = New-VcRouteScript (Join-Path $out 'route.vsc') -Menu:$Menu -BootOnly:($Shots.Count -gt 0); "input script: $env:VICECITY_INPUT_SCRIPT" } else { Remove-Item Env:VICECITY_INPUT_SCRIPT -ErrorAction SilentlyContinue }   # -NoInput: the game is started, watched through its log and photographed with PrintWindow; NO key, click or focus change is sent
. "$r\launcher\vc-config.ps1"; . "$r\launcher\vc-profiles.ps1"; . "$r\launcher\vc-record.ps1"   # the SAME recording settings the user has (Recording page of the launcher)
$script:Skipped=0
Get-Process vicecity,vicecity-diag,vicecity-x -EA SilentlyContinue | Stop-Process -Force
Start-Sleep 2
$logDir = if($Old){ Join-Path $Old 'logs' } else { Join-Path $r 'logs' }
$launch="-SeriesS -NoRecord" + $(if($Gpu -eq 1){' -AdapterIndex 1'}) + " $Extra"
# (start-game.ps1 deletes every VICECITY_* variable of the caller: the script and the test's settings go in through its own -Set "NAME=v;NAME2=v")
if($useScript){ $setPairs = @("VICECITY_INPUT_SCRIPT=$env:VICECITY_INPUT_SCRIPT") + @($TestSet | Where-Object { $_ }); $launch += " -Set `"$($setPairs -join ';')`"" }
elseif($TestSet){ $launch += " -Set `"$(@($TestSet) -join ';')`"" }

$rec=$null; $recSet=$null
if(-not $NoVideo){
  # The user's saved recording settings (or the hardware scan when the user has none): video or screenshots, which card encodes, fps,
  # size, quality. Only the place differs: Tests\AI\Recordings_Photos\<name>\ (the user's own go to Tests\User).
  $cards=@(Get-VcCards "$r\bin\vicecity.exe")
  $recSet=Get-VcTestRecordSettings $Gpu $cards
  if($Extra -match 'Ultrawide'){ $recSet.Region='0,0,2560,1080' } elseif(-not $recSet.Region){ $recSet.Region='320,0,1920,1080' }   # the game's area only
  $rec=Start-VcRecording $recSet $cards $out
  if($rec){ "recording: $($recSet.Mode), encoder $($recSet.Encoder), $($recSet.Fps) fps, $($recSet.Width) wide, gpu $($recSet.Gpu)" }
}
$os=Get-CimInstance Win32_OperatingSystem; "commit before the run: {0:N1} of {1:N1} GB in use, free RAM {2:N1} GB (the game needs about 20-35 GB of commit)" -f (($os.TotalVirtualMemorySize-$os.FreeVirtualMemory)/1MB),($os.TotalVirtualMemorySize/1MB),($os.FreePhysicalMemory/1MB)
$sw=[Diagnostics.Stopwatch]::StartNew()
if($Old){ Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$Old\bin\launch.ps1`" -SeriesS" } else { Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$r\launcher\start-game.ps1`" $launch" }
$world=0
if($NoInput -or $Shots.Count){
  # no input at all (-NoInput), or the scripted boot only (-Shots): wait, note the world, photograph the window
  if($Shots.Count){ $Seconds=($Shots | Measure-Object -Maximum).Maximum + 3; $shotList=@($Shots | Sort-Object) } else { $shotList=@() }
  $next=30; $seen=$false
  while($sw.Elapsed.TotalSeconds -lt $Seconds){
    # (the window does not exist for the first seconds: wait on the PROCESS, stop early only if it was there and is gone)
    $any=@(Get-Process vicecity,vicecity-x,vicecity-diag -EA SilentlyContinue).Count -gt 0
    if($any){ $seen=$true } elseif($seen){ break }
    $g=Game; if($g -and $g.MainWindowTitle -match '(\d+) draws' -and [int]$Matches[1] -gt 1000 -and -not $world){ $world=[int]$sw.Elapsed.TotalSeconds }
    if($shotList.Count){ if($sw.Elapsed.TotalSeconds -ge $shotList[0]){ [void](Save-GameWindow ("$out\window-{0}.png" -f $shotList[0])); $shotList=@($shotList | Select-Object -Skip 1) } }
    elseif($sw.Elapsed.TotalSeconds -ge $next){ [void](Save-GameWindow "$out\window-$next.png"); $next+=30 }
    Start-Sleep 2
  }
} else {
# boot: press Enter until the world draws
while($sw.Elapsed.TotalSeconds -lt 110){
  $g=Game; if(-not $g){ Start-Sleep 2; continue }
  if($g.MainWindowTitle -match '(\d+) draws' -and [int]$Matches[1] -gt 1000){ $world=[int]$sw.Elapsed.TotalSeconds; break }
  if($sw.Elapsed.TotalSeconds -gt 25){ Focus; Key 'enter'; Start-Sleep 7 } else { Start-Sleep 3 }
  if($script:Refused -ge 3){ break }
}
# cutscenes: skipped by time
$s=0; Start-Sleep 4
while($sw.Elapsed.TotalSeconds -lt 136 -and (Game) -and $script:Refused -lt 3){ Focus; $s++; Key @('enter','x')[$s % 2] 3000; Start-Sleep 3 }
# the route (about 30 s), from the same moment each run
$cpu=0
if((Game) -and $script:Refused -lt 3 -and -not ($Menu -and $useScript)){
  Focus; $c0=(Game).TotalProcessorTime.TotalSeconds; $t0=$sw.Elapsed.TotalSeconds
  Key w 2000; Pan 1200; Pan 1200; Key a 2000; Pan -1200; Key s 2500; Pan -1200; Pan -1200
  Key d 2500; Key w 3000; Pan 2400 3000; Key a 1500; Key w 2000; Pan -1200
  if(Game){ $cpu=((Game).TotalProcessorTime.TotalSeconds-$c0)/($sw.Elapsed.TotalSeconds-$t0) }
}
}   # (end of the input route; -NoInput skipped it)
if($script:Refused -ge 3){ "ABORTED: the game window could not be brought to the front 3 times (another window has the focus). No key or click was sent to it; nothing was typed into your windows." }
if($Menu -and $useScript -and (Game)){   # the settings screen through the pad script (route-script.ps1 -Menu): window pictures at the script's moments, no focus needed
  foreach($tt in 142,146,150,154,158){ while($sw.Elapsed.TotalSeconds -lt $tt -and (Game)){ Start-Sleep -Milliseconds 300 }; if(Game){ [void](Save-GameWindow ("$out\menu-{0}.png" -f $tt)) } }
}
if($Menu -and -not $useScript -and -not $NoInput -and (Game) -and $script:Refused -lt 3){   # the in-game settings screen: ~ opens, the picture is taken, a click on the second tab, F10 does nothing, ~ closes
  Add-Type -AssemblyName System.Drawing
  function Shot($n){ $b=New-Object Drawing.Bitmap 2560,1080; $g=[Drawing.Graphics]::FromImage($b); $g.CopyFromScreen(0,0,0,0,$b.Size); $b.Save("$out\$n.png"); $g.Dispose(); $b.Dispose() }
  Focus; Shot 'menu-0-before'; Key grave; Start-Sleep 2; Shot 'menu-1-open'; Start-Sleep 3; Shot 'menu-2-open-3s-later'
  Add-Type -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y); [DllImport("user32.dll")] public static extern void mouse_event(uint f,int dx,int dy,uint d,IntPtr e);' -Name M -Namespace W
  function ClickAt($px,$py){ if(-not (InFront)){ $script:Skipped++; return }; [W.M]::SetCursorPos($px,$py)|Out-Null; Start-Sleep -Milliseconds 400; [W.M]::mouse_event(2,0,0,0,[IntPtr]::Zero); Start-Sleep -Milliseconds 300; [W.M]::mouse_event(4,0,0,0,[IntPtr]::Zero); Start-Sleep -Milliseconds 2500 }
  ClickAt 1348 26; Shot 'menu-2b-controls-tab-clicked'; ClickAt 838 180; Shot 'menu-2c-gamepad'; ClickAt 665 180; ClickAt 935 283; Shot 'menu-2d-waiting-for-a-key'; Key esc; Start-Sleep 1; Shot 'menu-2e-cancelled'; ClickAt 1211 26
  Key f10; Start-Sleep 1; Shot 'menu-3-after-f10'
  Key grave; Start-Sleep 2; Shot 'menu-4-closed'
}$alive=[bool](Game) -or @(Get-Process vicecity,vicecity-x,vicecity-diag -EA SilentlyContinue).Count -gt 0
if($Old){ $og=Game; if($og){ [void]$og.CloseMainWindow(); [void]$og.WaitForExit(15000); if(-not $og.HasExited){ $og.Kill() } } }   # the older package: close the window it opened (nothing else is stopped)
Get-Process vicecity,vicecity-diag,vicecity-x -EA SilentlyContinue | Stop-Process -Force
Start-Sleep 3
Stop-VcRecording $rec
Copy-Item "$logDir\play.log" "$out\play.log" -Force; New-Item -ItemType Directory -Force "$runtime\Tests\AI\Logs_Notes" | Out-Null; Copy-Item "$logDir\play.log" "$runtime\Tests\AI\Logs_Notes\$Name.log" -Force
if(Test-Path "$logDir\play.log.err"){ Get-Content "$logDir\play.log.err" | Add-Content "$out\play.log" }
if($rec -and $recSet.Mode -eq 'video'){ & (Find-VcFfmpeg) -hide_banner -loglevel error -i "$out\video.mkv" -vf "fps=1/6,scale=480:-1,tile=5x6" -frames:v 1 -y "$out\sheet.png" }

$log=Get-Content "$out\play.log" | % { $_ -replace '\x1b\[[0-9;]*m','' }
$ms=@($log | Select-String '([\d.]+) ms/frame \(.*?, (\d+) draws' | % { [pscustomobject]@{ms=[double]$_.Matches[0].Groups[1].Value; d=[int]$_.Matches[0].Groups[2].Value} } | ? d -gt 1000 | Select-Object -Last 6)
$med=if($ms){ ($ms.ms | Sort-Object)[[int][math]::Floor($ms.Count/2)] }
"$Name gpu$Gpu world@${world}s alive=$alive skippedKeys=$($script:Skipped) cpuCores={0:N1}" -f $cpu
"median ms $med  (" + (($ms | % { "$($_.ms)/$($_.d)" }) -join ' ') + ")"
$v=$log | Select-String "own in use (\d+) MB of a budget of (\d+)" | Select-Object -Last 1; if($v){ "vram $($v.Matches[0].Groups[1].Value)/$($v.Matches[0].Groups[2].Value)" }
$hr=$log | Select-String 'commit headroom fell below' | Select-Object -First 1
if($hr){ $m=[regex]::Match($hr.Line,'used_mib=(\d+) limit_mib=(\d+)'); "MEMORY: Windows commit fell to $([math]::Round(([int]$m.Groups[2].Value-[int]$m.Groups[1].Value)/1024,1)) GB free during this run ($([math]::Round([int]$m.Groups[1].Value/1024,1)) of $([math]::Round([int]$m.Groups[2].Value/1024,1)) GB): the game was starved, these numbers are NOT a clean measurement. Close big programs or raise the page file to 48-64 GB, then run again." } else { "memory: commit headroom stayed above 4 GB (clean)" }$x=$log | Select-String '(\d+) refusals' | Select-Object -Last 1; if($x){ "refusals/60s $($x.Matches[0].Groups[1].Value)" }
$log | Select-String 'unhandled exception|panicked|device removed|out of memory' | Select-Object -First 2 | % { $_.Line.Substring(0,[Math]::Min(160,$_.Line.Length)) }
if($rec){ "video+sheet: $out" }
$acct=Get-Content "$out\play.log" | Select-String "the layer's memory on the host" | Select-Object -Last 1
if($acct){ $a=$acct.Line -replace '\x1b\[[0-9;]*m',''
  "card MB: " + [regex]::Match($a,'on the card (\d+: .*?); free in').Groups[1].Value + " | heap free " + [regex]::Match($a,"heaps there (\d+) \(of it in the streamed textures' heaps (\d+)").Value -replace "heaps there ","" }
$b=Get-Content "$out\play.log" | Select-String 'pool budget lowered' | Select-Object -First 1; if($b){ [regex]::Match($b.Line,'from \d+ MB to \d+ MB').Value }
$last=Get-Content "$out\play.log" | Select-String "the layer's memory on the host" | Select-Object -Last 1
if($last){ $a=$last.Line -replace '\x1b\[[0-9;]*m',''; "streamed " + [regex]::Match($a,'streamed textures (\d+)').Groups[1].Value + " geometry " + [regex]::Match($a,'geometry pieces (\d+)').Groups[1].Value + " " + [regex]::Match($a,'the use (over|under) it by \d+').Value }
$pc=0; Get-Content "$out\play.log" | Select-String "(\d+) in the PC's memory \((\d+) MB\)" | % { $pc+=[int]$_.Matches[0].Groups[2].Value }; "spilled to PC MB (sum): $pc"
