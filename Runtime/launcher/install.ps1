# install.ps1: the ViceCity installer. It gets a fresh copy of this repository from "just downloaded" to "ready to play":
#   1. looks at what this PC has (Windows tools the build needs) and prints the PLAN: what is already there, what will be installed
#   2. installs what is missing with winget (Microsoft's package manager, part of Windows 11): asks before each one, or -Yes for all
#        Visual Studio Build Tools (the C++ linker Rust needs), Rust (rustup), Git, the Windows 10/11 SDK (dxc, the shader compiler)
#   3. runs launcher\setup.ps1: makes the folders, saves the game folder, fetches Microsoft's Agility SDK, builds the program
#        (bin\vicecity.exe), the replacement shaders and ViceCity.exe, then prints what is still missing
# It never touches the game files, and it does not download NVIDIA or AMD files: the upscaler DLLs (DLSS, FidelityFX) are the
# vendors' own and are reported at the end with where to get them. The window wizard (ViceCity.exe, step 4) runs this for you.
#   install.ps1                         plan, then install what is missing (asks first), then set up and build
#   install.ps1 -Check                  only print the plan and the setup report, change nothing
#   install.ps1 -Yes                    no questions
#   install.ps1 -GameDir D:\MyGame      the folder with game_scarlett_master.exe (passed on to setup.ps1)
#   install.ps1 -NoBuild                install the tools and set up, skip the cargo build
#   install.ps1 -Simulate cargo,dxc     TEST ONLY: pretend these are missing (cargo, git, dxc, vs) to see the plan; installs nothing
param([switch]$Check, [switch]$Yes, [string]$GameDir = '', [switch]$NoBuild, [string[]]$Simulate = @())
$ErrorActionPreference = 'Stop'
$Simulate = @($Simulate | ForEach-Object { $_ -split ',' } | Where-Object { $_ })     # powershell -File passes cargo,dxc as one string

# One row per prerequisite: what it is for, how to detect it, the winget package, the extra winget arguments.
function Test-VcTool([string]$Name, [string[]]$Pretend) {
    if ($Pretend -contains $Name) { return $false }
    switch ($Name) {
        'vs' {
            $vw = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
            if (-not (Test-Path $vw)) { return $false }
            return [bool](& $vw -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath)
        }
        'cargo' { return [bool](Get-Command cargo -ErrorAction SilentlyContinue) -or (Test-Path (Join-Path $env:USERPROFILE '.cargo\bin\cargo.exe')) }
        'git' { return [bool](Get-Command git -ErrorAction SilentlyContinue) }
        'dxc' {
            if ($env:DXC -and (Test-Path $env:DXC)) { return $true }
            return [bool](Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin\*\x64\dxc.exe' -ErrorAction SilentlyContinue | Select-Object -First 1) -or [bool](Get-Command dxc -ErrorAction SilentlyContinue)
        }
    }
}
function Get-VcInstallPlan([string[]]$Pretend = @()) {
    $rows = @(
        @{ Key = 'vs';    What = 'Visual Studio Build Tools (C++ linker, needed by Rust)'; Id = 'Microsoft.VisualStudio.2022.BuildTools'; Extra = @('--override', '--quiet --wait --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'); Size = 'about 3-6 GB' },
        @{ Key = 'cargo'; What = 'Rust (rustup, cargo)'; Id = 'Rustlang.Rustup'; Extra = @(); Size = 'about 300 MB' },
        @{ Key = 'git';   What = 'Git'; Id = 'Git.Git'; Extra = @(); Size = 'about 70 MB' },
        @{ Key = 'dxc';   What = 'Windows 10/11 SDK (dxc, the shader compiler)'; Id = 'Microsoft.WindowsSDK.10.0.26100'; Extra = @(); Size = 'about 1-2 GB' }
    )
    foreach ($r in $rows) { $r.Present = (Test-VcTool $r.Key $Pretend) }
    return $rows
}

$here = Split-Path -Parent $PSScriptRoot                 # the program folder
# A release package: the program is built and there is no source, so no build tools are installed.
$prebuilt = (-not (Test-Path (Join-Path $here 'source\Cargo.toml'))) -and (Test-Path (Join-Path $here 'bin\vicecity.exe'))
$plan = if ($prebuilt) { @() } else { Get-VcInstallPlan $Simulate }
''
'ViceCity installer - the plan'
'-----------------------------'
if ($prebuilt) { '  the program is already built (bin\vicecity.exe): no build tools are needed' }
foreach ($r in $plan) { if ($r.Present) { '  already there   ' + $r.What } else { '  WILL INSTALL    ' + $r.What + '   (' + $r.Size + ', winget ' + $r.Id + ')' } }
$todo = @($plan | Where-Object { -not $_.Present })
if (-not (Get-Command winget -ErrorAction SilentlyContinue) -and $todo.Count -and -not $Simulate.Count) {
    ''
    'winget (Windows 11 "App Installer") was not found, so the installer cannot install these for you. Install them by hand:'
    foreach ($r in $todo) { '  ' + $r.What + '  ->  winget id ' + $r.Id + ' (or the vendor''s own download page)' }
    if (-not $Check) { throw 'install the tools above, then run this installer again' }
}
if ($Simulate.Count) { ''; 'Simulation only: nothing is installed.'; $Check = $true }

if (-not $Check -and $todo.Count) {
    ''
    foreach ($r in $todo) {
        if (-not $Yes) {
            $a = (Read-Host ('Install ' + $r.What + '? [Y/n]')).Trim()
            if ($a -match '^[nN]') { 'skipped ' + $r.What; continue }
        }
        'Installing ' + $r.What + ' ...'
        $wargs = @('install', '--id', $r.Id, '-e', '--silent', '--accept-package-agreements', '--accept-source-agreements') + $r.Extra
        & winget @wargs
        if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne -1978335189) { Write-Host ('  winget stopped with code ' + $LASTEXITCODE + ' for ' + $r.Id) -ForegroundColor Yellow }   # -1978335189 = already installed
    }
    # new tools in this window: put the usual places on PATH
    $env:Path = $env:Path + ';' + (Join-Path $env:USERPROFILE '.cargo\bin') + ';' + 'C:\Program Files\Git\cmd'
}

''
'Setup'
'-----'
$setup = Join-Path $PSScriptRoot 'setup.ps1'
$sargs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $setup)
if ($GameDir) { $sargs += @('-GameDir', $GameDir) }
if ($Check) { $sargs += '-Check' }
if ($NoBuild) { $sargs += '-NoBuild' }
$lines = New-Object System.Collections.Generic.List[string]
& powershell @sargs 2>&1 | ForEach-Object { $s = "$_"; $lines.Add($s); $s }
$code = if ($lines | Where-Object { $_ -like 'READY*' }) { 0 } else { 1 }       # setup.ps1 ends with READY or NOT READY
''
if (-not $Check) { 'The first start builds the graphics cache for your card (10-30 minutes, once): ViceCity.exe, step 4, "Build the graphics cache".' }
exit $code
