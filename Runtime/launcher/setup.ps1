# setup.ps1: gets a fresh clone ready to build and run. Safe to run again. (It also replaces the old configure.cmd: -GameDir names the game folder.)
#   powershell -ExecutionPolicy Bypass -File launcher\setup.ps1                     full setup
#   powershell -ExecutionPolicy Bypass -File launcher\setup.ps1 -GameDir D:\AGT6    name the game folder
#   powershell -ExecutionPolicy Bypass -File launcher\setup.ps1 -Check              only report what is missing
#   -Root <folder>   where caches and saves go (default: the program folder)
#   -NoBuild         skip the cargo build
# What it does: creates the folders the project needs (Game, Game\Caches, Tests, bin, Data, logs), writes
# config\vicecity.ini (game_dir, data_root), fetches the Agility SDK into bin\D3D12, builds bin\vicecity.exe and bin\shader-replace,
# builds ViceCity.exe (tools\build-launcher-exe.ps1). It never touches the game files.
param([string]$GameDir = '', [string]$Root = '', [switch]$Check, [switch]$NoBuild, [string[]]$PretendCard = @())
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot                 # the program folder
$workspace = Split-Path -Parent $repo
Set-Location $repo
# A release package has the built program and no source: no build tools are needed and nothing is built.
$prebuilt = (-not (Test-Path 'source\Cargo.toml')) -and (Test-Path 'bin\vicecity.exe')
. (Join-Path $PSScriptRoot 'vc-config.ps1')
. (Join-Path $PSScriptRoot 'vc-profiles.ps1')
$missing = New-Object System.Collections.Generic.List[string]
function Need($ok, $what, $how) { if ($ok) { "  ok       $what" } else { "  MISSING  $what`n           -> $how"; $script:missing.Add($what) } }

'1. Tools'
if ($prebuilt) { '  ok       the program is already built (bin\vicecity.exe): no build tools needed' } else {
Need ([bool](Get-Command cargo -EA SilentlyContinue)) 'Rust (cargo)' 'install rustup from https://rustup.rs (rust-toolchain.toml picks the version)'
Need ([bool](Get-Command git -EA SilentlyContinue)) 'git' 'https://git-scm.com'
$dxc = Get-ChildItem 'C:\Program Files (x86)\Windows Kits\10\bin\*\x64\dxc.exe' -EA SilentlyContinue | Select-Object -Last 1
Need ([bool]($dxc -or $env:DXC -or (Get-Command dxc -EA SilentlyContinue))) 'dxc (shader compiler)' 'install the Windows 10/11 SDK, or set DXC to dxc.exe'
}

'0. Folders the project needs (and git rules, when the AI Files\Tools folder is there)'
if (-not $Check) {
    $folders = 'Game', 'Tests\AI\Logs_Notes', 'Tests\AI\Recordings_Photos', 'Tests\User\Logs_Notes', 'Tests\User\Recordings_Photos',
        'Game\Caches', 'Game\Player Data', 'Runtime\bin', 'Runtime\Data', 'Runtime\logs'
    $list = Join-Path $workspace 'AI Files\Tools\empty-folders.txt'
    if (Test-Path $list) { $folders = @(Get-Content $list | Where-Object { $_.Trim() -and -not $_.StartsWith('#') } | ForEach-Object { $_.Trim() }) }
    foreach ($f in $folders) { New-Item -ItemType Directory -Force (Join-Path $workspace $f) | Out-Null }
    $rules = Join-Path $workspace 'AI Files\Tools\ignore-rules.txt'
    if ((Test-Path (Join-Path $workspace '.git')) -and (Test-Path $rules)) { git -C $workspace config core.excludesFile $rules.Replace('\', '/') }
    '  folders made'
}
'2. Folders for caches and saves (Game\Caches\<card>, Game\Player Data\<card>; the launcher makes the card folders)'
if (-not $Root) { $Root = (Get-VcConfig)['data_root'] }
"  root: $Root"
if (-not $Check) {
    New-Item -ItemType Directory -Force (Join-Path $Root 'Data'), (Join-Path ((Get-VcConfig)['game_dir']) 'Caches'), (Join-Path ((Get-VcConfig)['game_dir']) 'Player Data') | Out-Null   # Runtime\Data holds only profiles.json
    Set-VcConfigValue data_root $Root
}

'3. The game folder (the one that holds game_scarlett_master.exe)'
if (-not $GameDir) { $GameDir = (Get-VcConfig)['game_dir'] }
if ($GameDir -and -not $Check -and (Test-Path (Join-Path $GameDir 'game_scarlett_master.exe'))) { Set-VcConfigValue game_dir (Resolve-Path $GameDir).Path }
Need ($GameDir -and (Test-Path (Join-Path $GameDir 'game_scarlett_master.exe'))) 'game_scarlett_master.exe' 'run: launcher\setup.ps1 -GameDir <your game folder>  (your own copy of the game; it is never part of this repo)'

'4. Files the runtime loads from bin\ (not in git)'
$agility = (Test-Path 'bin\D3D12\D3D12Core.dll') -and (Test-Path 'bin\D3D12\d3d12SDKLayers.dll')
if (-not $agility -and -not $Check) {
    try {
        $tmp = Join-Path ([IO.Path]::GetTempPath()) ('agility-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory $tmp | Out-Null
        Invoke-WebRequest 'https://www.nuget.org/api/v2/package/Microsoft.Direct3D.D3D12/1.620.2' -OutFile "$tmp\p.zip" -UseBasicParsing
        Expand-Archive "$tmp\p.zip" "$tmp\x" -Force
        $bin = "$tmp\x\build\native\bin\x64"
        if ((Get-AuthenticodeSignature "$bin\D3D12Core.dll").Status -eq 'Valid') {
            New-Item -ItemType Directory -Force 'bin\D3D12' | Out-Null
            Copy-Item "$bin\D3D12Core.dll", "$bin\d3d12SDKLayers.dll" 'bin\D3D12' -Force
            $agility = $true
        }
    } catch { "  download failed: $($_.Exception.Message)" }
}
Need $agility 'bin\D3D12\D3D12Core.dll + d3d12SDKLayers.dll (Microsoft Agility SDK 1.620.2)' 'NuGet package Microsoft.Direct3D.D3D12, folder build\native\bin\x64'
# Only what this PC's graphics cards use (start-game.ps1, upscaler = auto: DLSS on RTX cards, FSR on every other card).
$cardsHere = if ($PretendCard.Count) { @($PretendCard | ForEach-Object { $_ -split ',' } | Where-Object { $_ } | ForEach-Object { New-VcCard -1 $_ 0 '' }) } else { @(Get-VcCards (Join-Path $repo 'bin\vicecity.exe')) }
$upscalers = Get-VcRequiredUpscalers $cardsHere
foreach ($c in $cardsHere) { $sn = Get-VcSupportNote $c; if ($sn) { '  WARNING  ' + $c.Name + ': ' + $sn } }
"  graphics cards: " + $(if ($cardsHere) { ($cardsHere | ForEach-Object { "$($_.Name) [$($_.Vendor)]" }) -join '; ' } else { 'none found (both upscaler sets are asked for)' })
# The upscaler DLLs are the vendors' own, published in their public repositories and signed by them: fetched here for the cards of THIS
# PC only, when missing, and kept only if the vendor's signature is valid (a file that is not theirs is thrown away).
function Get-VcVendorDll([string]$Url, [string]$Dest, [string]$Signer) {
    if (Test-Path $Dest) { return }
    $name = Split-Path -Leaf $Dest
    try {
        New-Item -ItemType Directory -Force (Split-Path -Parent $Dest) | Out-Null
        $tmp = "$Dest.download"
        "  fetching $name ..."
        Invoke-WebRequest $Url -OutFile $tmp -UseBasicParsing
        $sig = Get-AuthenticodeSignature $tmp
        if ($sig.Status -eq 'Valid' -and $sig.SignerCertificate.Subject -like "*$Signer*") { Move-Item $tmp $Dest -Force; "  ok       $name (signed by $Signer)" }
        else { Remove-Item $tmp -Force; "  NOT USED ${name}: it is not signed by $Signer" }
    } catch { "  download failed for ${name}: $($_.Exception.Message)"; Remove-Item "$Dest.download" -ErrorAction SilentlyContinue }
}
if (-not $Check) {
    if ($upscalers -contains 'dlss') { foreach ($f in 'nvngx_dlss.dll', 'nvngx_dlssd.dll', 'nvngx_dlssg.dll') { Get-VcVendorDll "https://raw.githubusercontent.com/NVIDIA/DLSS/main/lib/Windows_x86_64/rel/$f" "bin\dlss\$f" 'NVIDIA' } }
    if ($upscalers -contains 'fsr') { foreach ($f in 'amd_fidelityfx_loader_dx12.dll', 'amd_fidelityfx_upscaler_dx12.dll', 'amd_fidelityfx_framegeneration_dx12.dll') { Get-VcVendorDll "https://raw.githubusercontent.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/main/Kits/FidelityFX/signedbin/$f" "bin\fsr\$f" 'Advanced Micro Devices' } }
}
if ($upscalers -contains 'dlss') { Need ((Test-Path 'bin\dlss\nvngx_dlss.dll')) 'bin\dlss\nvngx_dlss.dll (RTX cards; also nvngx_dlssd.dll, nvngx_dlssg.dll)' 'NVIDIA DLSS SDK (github.com/NVIDIA/DLSS), "lib\Windows_x86_64\rel"' } else { '  not needed  bin\dlss (DLSS is for RTX cards; none here)' }
if ($upscalers -contains 'fsr') { Need ((Test-Path 'bin\fsr\amd_fidelityfx_loader_dx12.dll')) 'bin\fsr\amd_fidelityfx_*_dx12.dll (loader, upscaler, framegeneration)' 'AMD FidelityFX SDK release binaries' } else { '  not needed  bin\fsr (FSR is for non-RTX cards; none here)' }
Need ((Test-Path 'bin\vcruntime140.dll')) 'bin\vcruntime140.dll, vcruntime140_1.dll, msvcp140.dll' 'copy them from C:\Windows\System32 (Visual C++ redistributable)'

'5. Memory (commit limit = RAM + page file; the game can ask for about 48 GB)'
$mem = Get-VcMemory
if ($mem.Warn) { '  WARNING  ' + $mem.Warn } else { "  ok       RAM $($mem.RamGB) GB + page file $($mem.PageFileGB) GB = $($mem.CommitLimitGB) GB" }
if ($mem.Advice) { '  ADVICE   ' + $mem.Advice + ' Run: launcher\set-pagefile.ps1, then restart the PC before the first launch.' }
if ($mem.HeadroomWarn) { '  WARNING  ' + $mem.HeadroomWarn }

'5b. CPU and disks (speed of the first cache build and of the streaming)'
$cpu = Get-VcCpu
"  CPU: $($cpu.Name), $($cpu.Cores) cores / $($cpu.Threads) threads ($($cpu.Tier))"
if ($cpu.Note) { '  WARNING  ' + $cpu.Note }
$cfgNow = Get-VcConfig
$freeGb = Get-VcFreeSpaceGb ([string]$cfgNow['data_root'])
"  free space for the caches and saves: $freeGb GB"
$freeNote = Get-VcFreeSpaceNote $freeGb 'the caches and saves'
if ($freeNote) { '  ' + $freeNote }
foreach ($pair in @(@('the game', [string]$cfgNow['game_dir']), @('the caches and saves', [string]$cfgNow['data_root']))) {
    if (-not $pair[1]) { continue }
    $type = Get-VcStorageType $pair[1]
    "  $($pair[0]): $type ($($pair[1]))"
    $note = Get-VcStorageNote $type $pair[0]
    if ($note) { '  ' + $note }
}

'6. Build'
if (-not $Check -and -not $NoBuild -and -not $prebuilt -and $missing -notcontains 'Rust (cargo)') {
    Push-Location (Join-Path $repo 'source')          # the Rust workspace (Cargo.toml, rust-toolchain.toml, .cargo) is in Runtime\source
    cargo build --release -p vicecity --features "hwrt subrender"
    $buildExit = $LASTEXITCODE; Pop-Location
    if ($buildExit -ne 0) { throw 'cargo build failed' }
    Copy-Item 'source\target\release\vicecity.exe' 'bin\vicecity.exe' -Force
    if (Test-Path 'source\target\shader-replace') {
        New-Item -ItemType Directory -Force 'bin\shader-replace' | Out-Null
        Copy-Item 'source\target\shader-replace\*' 'bin\shader-replace' -Recurse -Force
    }
    '  built bin\vicecity.exe and bin\shader-replace'
    powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repo 'tools\build-launcher-exe.ps1')
} else { '  skipped' }

''
if ($missing.Count) { "NOT READY, missing: $($missing -join '; ') (launcher\install.ps1 installs the Windows tools for you)" } else { 'READY. Start the game: double-click ViceCity.exe in the workspace root (profile screen: mode S/X, card, preset Low/Medium/High)' }
