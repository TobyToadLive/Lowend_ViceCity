# set-pagefile.ps1: make the Windows page file big enough for the game (RAM + page file = 64 GB of memory the game can ask for).
#   set-pagefile.ps1 -Check        show what is now, what is wanted and whether the disk has room; changes nothing, needs no admin
#   set-pagefile.ps1               do it: asks Windows for administrator rights (the UAC window: you press Yes), sets a FIXED size
#                                  (start = maximum, so it never grows in the middle of a game) on the system drive.
#   set-pagefile.ps1 -SizeGB 40    another size
# The change takes effect after a RESTART of the PC: do that before you start the game for the first time. Nothing else is touched.
param([switch]$Check, [int]$SizeGB = 0, [switch]$Elevated)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'vc-config.ps1')
$mem = Get-VcMemory
$drive = $env:SystemDrive
$want = if ($SizeGB -gt 0) { $SizeGB } else { $mem.NeedPageFileGB }
$free = [math]::Round((Get-PSDrive ($drive.TrimEnd(':'))).Free / 1GB)
$cur = Get-CimInstance Win32_PageFileSetting -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "$drive*" } | Select-Object -First 1
"memory now:   RAM $($mem.RamGB) GB + page file $($mem.PageFileGB) GB = $($mem.CommitLimitGB) GB the game can ask for"
"page file set: " + $(if ($cur) { "$($cur.Name) start $($cur.InitialSize) MB, maximum $($cur.MaximumSize) MB" } else { 'none set by hand (Windows manages it)' })
if ($want -le 0) { "nothing to do: the page file is big enough for $($mem.RamGB) GB of RAM."; return }
"wanted:        a fixed page file of $want GB on $drive (then RAM + page file = $($mem.RamGB + $want) GB)"
"disk $drive :   $free GB free"
if ($free -lt ($want + 20)) { throw "only $free GB free on ${drive}: a $want GB page file needs at least $($want + 20) GB free. Free some space or use -SizeGB with a smaller number." }
if ($Check) { 'check only: nothing changed.'; return }
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) {
    if ($Elevated) { throw 'could not get administrator rights' }
    'asking Windows for administrator rights (press Yes in the window that opens) ...'
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Elevated', '-SizeGB', $want)
    $p = Start-Process powershell.exe -ArgumentList $a -Verb RunAs -Wait -PassThru
    "done (exit $($p.ExitCode)). Restart the PC before you start the game."
    return
}
$cs = Get-CimInstance Win32_ComputerSystem
if ($cs.AutomaticManagedPagefile) { Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $false } }
$mb = $want * 1024
$name = "$drive\pagefile.sys"
if ($cur) { Set-CimInstance -InputObject $cur -Property @{ InitialSize = [uint32]$mb; MaximumSize = [uint32]$mb } }
else { New-CimInstance -ClassName Win32_PageFileSetting -Property @{ Name = $name; InitialSize = [uint32]$mb; MaximumSize = [uint32]$mb } | Out-Null }
$now = Get-CimInstance Win32_PageFileSetting | Where-Object { $_.Name -like "$drive*" } | Select-Object -First 1
"set: $($now.Name) start $($now.InitialSize) MB, maximum $($now.MaximumSize) MB. RESTART the PC to use it."