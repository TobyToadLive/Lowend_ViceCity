# build-installer-exe.ps1: builds ViceCity-Setup-<version>.exe from installers\Setup.cs with the portable zip embedded (called by make-release.ps1).
#   build-installer-exe.ps1 -Zip <ViceCity-Portable-x.zip> -Out <ViceCity-Setup-x.exe> [-Version x]
param([Parameter(Mandatory)][string]$Zip, [Parameter(Mandatory)][string]$Out, [string]$Version = '1.0.0')
$ErrorActionPreference = 'Stop'
$program = Split-Path -Parent $PSScriptRoot
$src = Join-Path $program 'installers\Setup.cs'
$ico = Join-Path $program 'Icons\ViceCity.ico'
$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { throw "no $csc (.NET Framework 4 compiler)" }
if (-not (Test-Path $src)) { throw "no $src" }
if (-not (Test-Path $Zip)) { throw "no $Zip" }
$args = @('/nologo', '/target:winexe', "/out:$Out", '/r:System.Windows.Forms.dll', '/r:System.Drawing.dll', '/r:System.IO.Compression.dll', '/r:System.IO.Compression.FileSystem.dll', "/resource:$Zip,payload.zip", "/win32manifest:NUL")
$manifest = Join-Path ([IO.Path]::GetTempPath()) 'vc-setup.manifest'
# asInvoker: the program asks for administrator rights only when the folder needs them (Setup.cs).
Set-Content $manifest '<?xml version="1.0" encoding="utf-8"?><assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0"><trustInfo xmlns="urn:schemas-microsoft-com:asm.v3"><security><requestedPrivileges><requestedExecutionLevel level="asInvoker" uiAccess="false"/></requestedPrivileges></security></trustInfo></assembly>' -Encoding utf8
$args = $args | Where-Object { $_ -notlike '/win32manifest*' }
$args += "/win32manifest:$manifest"
if (Test-Path $ico) { $args += "/win32icon:$ico" }
$args += $src
& $csc @args
if ($LASTEXITCODE -ne 0) { throw 'csc failed' }
Remove-Item $manifest -ErrorAction SilentlyContinue
"built $Out"