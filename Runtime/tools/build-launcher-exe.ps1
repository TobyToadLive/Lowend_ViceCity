# build-launcher-exe.ps1: builds <workspace root>\ViceCity.exe (the double-click launcher with the game icon; a window program, no console).
# The icon comes from Icons\ViceCity.ico; if only Icons\Game Cover.jpeg is there, the .ico is made from it
# (needs ImageMagick). The exe is not pushed to git; run this again on a new machine (launcher\setup.ps1 does).
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $here
$ico = Join-Path $here 'Icons\ViceCity.ico'
$cover = Join-Path $here 'Icons\Game Cover.jpeg'
if (-not (Test-Path $ico)) {
    if (-not (Test-Path $cover)) { throw "no $ico and no $cover" }
    magick $cover -define icon:auto-resize=256,128,64,48,32,16 $ico
    if ($LASTEXITCODE -ne 0) { throw 'ImageMagick could not make the icon' }
}
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { throw "no $csc (.NET Framework 4 compiler)" }
$out = Join-Path $root 'ViceCity.exe'
& $csc /nologo /target:winexe /r:System.Windows.Forms.dll /optimize+ "/win32icon:$ico" "/out:$out" (Join-Path $here 'launcher\ViceCity.cs')
if ($LASTEXITCODE -ne 0) { throw 'compile failed' }
"built $out"
