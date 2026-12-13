# update-apply.ps1: the second half of a release update. Install-VcReleaseUpdate (vc-update.ps1) downloads, verifies and unpacks the new
# version into a staging folder; THIS script waits for the launcher to close, copies the staged files over the install folder, and opens the
# launcher again. It is started from a temporary copy of itself (it replaces the launcher's own files, so it must not run from them).
#   update-apply.ps1 -Stage <unpacked new tree> -Target <install folder> [-WaitPid <launcher process id>] [-NoRelaunch] [-Cleanup <folder to delete after>]
# Never touched: the game and its caches and saves (Game\), test files (Tests\), the user's profiles and settings (Runtime\Data, Runtime\config\vicecity.ini,
# controls.ini, settings.ini), logs, and the vendor DLLs already fetched (Runtime\bin\dlss, fsr, D3D12). Nothing is deleted: files the new version no longer has stay.
param([Parameter(Mandatory)][string]$Stage, [Parameter(Mandatory)][string]$Target, [int]$WaitPid = 0, [switch]$NoRelaunch, [string]$Cleanup = '')
$ErrorActionPreference = 'Continue'
$log = Join-Path $Target 'Runtime\logs\update.log'
New-Item -ItemType Directory -Force (Split-Path -Parent $log) | Out-Null
function Say([string]$s) { ('{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $s) | Add-Content $log -Encoding UTF8 }
Say "update starts: $Stage -> $Target"
if ($WaitPid -gt 0) {
    $p = Get-Process -Id $WaitPid -ErrorAction SilentlyContinue
    if ($p) { [void]$p.WaitForExit(60000) }
}
# The launcher's own stub (Target\ViceCity.exe) waits for the wizard and ends a moment after it: wait for it too, or robocopy meets a locked ViceCity.exe.
$stubPath = Join-Path $Target 'ViceCity.exe'
$stubUntil = (Get-Date).AddSeconds(30)
while ((Get-Date) -lt $stubUntil) {
    $stub = @(Get-Process ViceCity -ErrorAction SilentlyContinue | Where-Object { $p = $null; try { $p = $_.Path } catch { }; $p -and ($p -ieq $stubPath) })
    if (-not $stub) { break }
    Start-Sleep -Milliseconds 400
}
# (the GAME only, from a bin folder: the launcher ViceCity.exe has the same name once case is ignored and is already closing; see Get-VcGameProcess)
Get-Process vicecity, vicecity-x, vicecity-diag -ErrorAction SilentlyContinue | Where-Object { $p = $null; try { $p = $_.Path } catch { }; -not ($p -and ((Split-Path -Leaf (Split-Path -Parent $p)) -ine 'bin')) } | Stop-Process -Force -ErrorAction SilentlyContinue
$xd = @('Game', 'Tests', 'Runtime\Data', 'Runtime\logs', 'Runtime\bin\dlss', 'Runtime\bin\fsr', 'Runtime\bin\D3D12') | ForEach-Object { Join-Path $Target $_ }
$xf = @('vicecity.ini', 'controls.ini', 'settings.ini')
$code = 0
for ($try = 1; $try -le 3; $try++) {
    robocopy $Stage $Target /E /R:2 /W:2 /NFL /NDL /NJH /NJS /NP /XD @($xd) /XF @($xf) | Out-Null
    $code = $LASTEXITCODE
    if ($code -lt 8) { break }
    Say "robocopy exit $code (try $try)"; Start-Sleep 3
}
if ($code -lt 8) { Say 'update copied' } else { Say "update FAILED (robocopy exit $code)" }
if ($Cleanup -and (Test-Path $Cleanup)) { Remove-Item $Cleanup -Recurse -Force -ErrorAction SilentlyContinue }
if (-not $NoRelaunch) {
    $exe = Join-Path $Target 'ViceCity.exe'
    if (Test-Path $exe) { Start-Process $exe -WorkingDirectory $Target; Say 'launcher started again' }
}
exit $(if ($code -lt 8) { 0 } else { 1 })