# vc-tools.ps1: the launcher's maintenance tools, taken from AmerLauncher (MorizBrasco/amer v5.2.4, GPL-3.0) and rewritten for ViceCity. Dot-source it (needs vc-config.ps1 first):
#   Get-VcUpscalerStatus                        which of the upscaler / frame-generation DLLs are in bin\ and whether each matches its pinned SHA-256
#   Install-VcUpscalerFiles -Dlss -Fsr -FrameGen   download the missing or wrong ones from the vendors' own GitHub (pinned commit / release), verify SHA-256, then write
#   Set-VcHighPerfGpu / Test-VcHighPerfGpu      Windows' "High performance" GPU preference for bin\vicecity.exe (HKCU, no administrator needed)
#   Set-VcShaderHeap -Mb 1024|2048              NVIDIA driver shader heap for the game (runs `vicecity.exe nv-profile` as administrator: one UAC prompt)
#   Clear-VcShaderCache                         deletes the compiled shaders and pipelines of this PC's cache (saves, settings, images stay)
#   Backup-VcSettings / Restore-VcSettingsBackup   settings.ini.launcher.bak: made once before the launcher changes a settings file
#   Set-VcTemporaryHz -Hz 60 / Restore-VcHz     60 Hz while the game runs on a faster display, put back after
# Everything that downloads goes through $script:VcDownload (a scriptblock {param($url,$path)}) so the tests can run offline.

$script:VcDownload = { param($url, $path)
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
    Invoke-WebRequest -Uri $url -OutFile $path -UseBasicParsing -TimeoutSec 900 -Headers @{ 'User-Agent' = 'ViceCity-launcher' }
}

# ---- pinned files (the same commits and hashes AmerLauncher pins; the vendors' own repositories)
$script:VcDlssBase = 'https://github.com/NVIDIA/DLSS/raw/9981c6350dc58c0ce21f024fd65e31e851c31689'
$script:VcFsrBase = 'https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/raw/7539ae8b6568ad29ed78a753404351daf3b5cca7/Kits/FidelityFX'
$script:VcStreamlineUrl = 'https://github.com/NVIDIA-RTX/Streamline/releases/download/v2.14.16/streamline-sdk-v2.14.16.zip'
$script:VcStreamlineSha = '32041E51DB0CAB709A271B72A352281B690C2ABBD669A827809401A5DD23956B'
function Get-VcUpscalerItems {
    @(
        [pscustomobject]@{ Group = 'Dlss'; Url = "$script:VcDlssBase/lib/Windows_x86_64/rel/nvngx_dlss.dll"; Dir = 'dlss'; Name = 'nvngx_dlss.dll'; Sha256 = 'D00B5B0AB29C3CA101B70C3A5ECB3A01B7EF33766A3383A28A18623083E6123E' }
        [pscustomobject]@{ Group = 'Dlss'; Url = "$script:VcDlssBase/LICENSE.txt"; Dir = 'dlss'; Name = 'LICENSE.txt'; Sha256 = 'D4216E39EBEF5F9B50A6712EBB37BEEB5379862A67733A9999C651F21592AAF0' }
        [pscustomobject]@{ Group = 'Fsr'; Url = "$script:VcFsrBase/signedbin/amd_fidelityfx_loader_dx12.dll"; Dir = 'fsr'; Name = 'amd_fidelityfx_loader_dx12.dll'; Sha256 = 'E2191D3C0828BE45EB8AFFD4E3EC0378F2293ADC345B772A7170EDCF3B021ECB' }
        [pscustomobject]@{ Group = 'Fsr'; Url = "$script:VcFsrBase/signedbin/amd_fidelityfx_upscaler_dx12.dll"; Dir = 'fsr'; Name = 'amd_fidelityfx_upscaler_dx12.dll'; Sha256 = 'AAD4FCCCCB29084A655F9A4F9F613BD22C8C03FB4A0F8840148CC6543B4CCACE' }
        [pscustomobject]@{ Group = 'Fsr'; Url = "$script:VcFsrBase/signedbin/amd_fidelityfx_framegeneration_dx12.dll"; Dir = 'fsr'; Name = 'amd_fidelityfx_framegeneration_dx12.dll'; Sha256 = 'E6843252F58B0341A0D80F6A20BC0D840643EE95BC48C22CAC08745344577BB6' }
        [pscustomobject]@{ Group = 'Fsr'; Url = "$script:VcFsrBase/docs/license.md"; Dir = 'fsr'; Name = 'LICENSE.md'; Sha256 = '32357259B965D6A8001E9E508BA60EDA6034027C5923A7D226FFBAFF813C2BFB' }
    )
}
# files taken out of the Streamline SDK zip (DLSS frame generation and its plugins)
function Get-VcStreamlineItems {
    @(
        [pscustomobject]@{ Entry = 'bin/x64/nvngx_dlssg.dll'; Dir = 'dlss'; Name = 'nvngx_dlssg.dll'; Sha256 = '8D59D49B36410DD6B62FEF2503A5871D347415BD85D943FA0848563A95DD50C7' }
        [pscustomobject]@{ Entry = 'bin/x64/sl.interposer.dll'; Dir = 'streamline'; Name = 'sl.interposer.dll'; Sha256 = 'B1D7395AEBD7B9722841D64DCF7433680020B6A8E421F851C16D5BA0C2182EDF' }
        [pscustomobject]@{ Entry = 'bin/x64/sl.common.dll'; Dir = 'streamline'; Name = 'sl.common.dll'; Sha256 = '38EEA3B4209AFC455636EA372B5933D65FCC13BECEC6C84D101DCFC4D8648F75' }
        [pscustomobject]@{ Entry = 'bin/x64/sl.dlss_g.dll'; Dir = 'streamline'; Name = 'sl.dlss_g.dll'; Sha256 = '3ED9538DF724993BEA8A050195A6A78B9C8C8A566D5B05ADE477AAB3C390E90F' }
        [pscustomobject]@{ Entry = 'bin/x64/sl.reflex.dll'; Dir = 'streamline'; Name = 'sl.reflex.dll'; Sha256 = '443577E869352436FF7EC8F4D9C90418D3E95368436CE219261E0F4F07A38122' }
        [pscustomobject]@{ Entry = 'bin/x64/sl.pcl.dll'; Dir = 'streamline'; Name = 'sl.pcl.dll'; Sha256 = '5698C38E722318681F215C9FE68E45B9BEDD51378ACC699D8EEE26E961E57770' }
        [pscustomobject]@{ Entry = 'license.txt'; Dir = 'streamline'; Name = 'license.txt'; Sha256 = '7B6F23E7D6F3AD6292F9308D2B42CDC3D82AE4E9B2ABB55F230279D83BEDD43D' }
    )
}
function Get-VcSha256([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Test-VcFileMatches([string]$Path, [string]$Sha256) { (Test-Path -LiteralPath $Path) -and ((Get-VcSha256 $Path) -ieq $Sha256) }

# One row per pinned file: Present (any file there), Verified (it is the pinned one). Users may use newer vendor DLLs: a present file with another hash is "Present, not the pinned version".
function Get-VcUpscalerStatus([string]$Bin = '') {
    if (-not $Bin) { $Bin = Join-Path (Split-Path -Parent $script:VcProgram) 'Runtime\bin' ; if (-not (Test-Path $Bin)) { $Bin = Join-Path $script:VcProgram 'bin' } }
    $rows = @()
    foreach ($i in (Get-VcUpscalerItems)) { $p = Join-Path (Join-Path $Bin $i.Dir) $i.Name; $rows += [pscustomobject]@{ Group = $i.Group; File = "$($i.Dir)\$($i.Name)"; Present = (Test-Path $p); Verified = (Test-VcFileMatches $p $i.Sha256) } }
    foreach ($i in (Get-VcStreamlineItems)) { $p = Join-Path (Join-Path $Bin $i.Dir) $i.Name; $rows += [pscustomobject]@{ Group = 'FrameGen'; File = "$($i.Dir)\$($i.Name)"; Present = (Test-Path $p); Verified = (Test-VcFileMatches $p $i.Sha256) } }
    $rows
}

# Downloads what is missing or differs, VERIFIES the SHA-256 before the file is moved into place (a mismatch throws and leaves the old file), returns how many files were written.
function Install-VcUpscalerFiles([switch]$Dlss, [switch]$Fsr, [switch]$FrameGen, [string]$Bin = '', [scriptblock]$Progress = $null) {
    if (-not $Bin) { $Bin = Join-Path $script:VcProgram 'bin' }
    $written = 0; $tmp = Join-Path ([IO.Path]::GetTempPath()) ('vc-upscaler-' + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory $tmp | Out-Null
    try {
        $direct = @(Get-VcUpscalerItems | Where-Object { ($_.Group -eq 'Dlss' -and $Dlss) -or ($_.Group -eq 'Fsr' -and $Fsr) })
        foreach ($i in $direct) {
            $dst = Join-Path (Join-Path $Bin $i.Dir) $i.Name
            if (Test-VcFileMatches $dst $i.Sha256) { continue }
            if ($Progress) { & $Progress "Downloading $($i.Name) ..." }
            $part = Join-Path $tmp $i.Name; & $script:VcDownload $i.Url $part
            if (-not (Test-VcFileMatches $part $i.Sha256)) { throw "SHA-256 mismatch for $($i.Name): the download is not the pinned file, nothing was installed." }
            New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null; Move-Item -LiteralPath $part -Destination $dst -Force; $written++
        }
        if ($FrameGen) {
            $need = @(Get-VcStreamlineItems | Where-Object { -not (Test-VcFileMatches (Join-Path (Join-Path $Bin $_.Dir) $_.Name) $_.Sha256) })
            if ($need.Count) {
                if ($Progress) { & $Progress 'Downloading the Streamline SDK (DLSS frame generation) ...' }
                $zip = Join-Path $tmp 'streamline.zip'; & $script:VcDownload $script:VcStreamlineUrl $zip
                if (-not (Test-VcFileMatches $zip $script:VcStreamlineSha)) { throw 'SHA-256 mismatch for the Streamline SDK zip: nothing was installed.' }
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                $z = [IO.Compression.ZipFile]::OpenRead($zip)
                try {
                    foreach ($i in $need) {
                        $e = $z.Entries | Where-Object { $_.FullName -eq $i.Entry } | Select-Object -First 1
                        if (-not $e) { throw "$($i.Entry) is not in the Streamline zip" }
                        $part = Join-Path $tmp $i.Name; [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $part, $true)
                        if (-not (Test-VcFileMatches $part $i.Sha256)) { throw "SHA-256 mismatch for $($i.Name) (from the zip): nothing was installed." }
                        $dst = Join-Path (Join-Path $Bin $i.Dir) $i.Name; New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null; Move-Item -LiteralPath $part -Destination $dst -Force; $written++
                    }
                } finally { $z.Dispose() }
            }
        }
    } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    return $written
}

# ---- Windows' per-program GPU preference (Settings > System > Display > Graphics): GpuPreference=2 = High performance. Needs no administrator.
$script:VcGpuPrefKey = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
function Test-VcHighPerfGpu([string]$Exe) {
    $v = (Get-ItemProperty -Path $script:VcGpuPrefKey -Name ([IO.Path]::GetFullPath($Exe)) -ErrorAction SilentlyContinue)
    if (-not $v) { return $false }
    return ([string]$v.([IO.Path]::GetFullPath($Exe))) -match 'GpuPreference=2'
}
function Set-VcHighPerfGpu([string]$Exe) {
    $full = [IO.Path]::GetFullPath($Exe)
    if (-not (Test-Path $script:VcGpuPrefKey)) { New-Item -Path $script:VcGpuPrefKey -Force | Out-Null }
    New-ItemProperty -Path $script:VcGpuPrefKey -Name $full -Value 'GpuPreference=2;' -PropertyType String -Force | Out-Null
}
function Remove-VcHighPerfGpu([string]$Exe) { Remove-ItemProperty -Path $script:VcGpuPrefKey -Name ([IO.Path]::GetFullPath($Exe)) -ErrorAction SilentlyContinue }

# ---- NVIDIA shader heap: `vicecity.exe nv-profile --mb N` writes the driver profile; the driver wants an administrator. -Mb is 1024 or 2048.
function Set-VcShaderHeap([int]$Mb, [string]$Exe = '', [switch]$NoElevate) {
    if ($Mb -notin 1024, 2048) { throw 'the shader heap is 1024 or 2048 MiB' }
    if (-not $Exe) { $Exe = Join-Path $script:VcProgram 'bin\vicecity.exe' }
    if (-not (Test-Path $Exe)) { throw "no ${Exe}: install and build the program first" }
    $a = @('nv-profile', '--mb', "$Mb")
    if ($NoElevate) { $p = Start-Process $Exe -ArgumentList $a -Wait -PassThru -WindowStyle Hidden } else { $p = Start-Process $Exe -ArgumentList $a -Verb RunAs -Wait -PassThru }
    return ($p.ExitCode -eq 0)
}

# ---- compiled shaders and pipelines of this PC (the cache is rebuilt by "Build graphics cache")
function Clear-VcShaderCache([string]$CacheDir) {
    if (-not $CacheDir -or -not (Test-Path $CacheDir)) { return 0 }
    $n = 0
    foreach ($sub in 'shaders', 'pipelines') {
        $d = Join-Path $CacheDir $sub
        if (Test-Path $d) { $n += @(Get-ChildItem $d -Recurse -File -ErrorAction SilentlyContinue).Count; Remove-Item $d -Recurse -Force -ErrorAction SilentlyContinue }
    }
    return $n
}

# ---- settings.ini backup (once, before the launcher changes it) and restore
function Backup-VcSettings([string]$Path) {
    $bak = "$Path.launcher.bak"
    if ((Test-Path $Path) -and -not (Test-Path $bak)) { Copy-Item -LiteralPath $Path -Destination $bak -Force; return $true }
    return $false
}
function Restore-VcSettingsBackup([string]$Path) {
    $bak = "$Path.launcher.bak"
    if (-not (Test-Path $bak)) { return $false }
    Copy-Item -LiteralPath $bak -Destination $Path -Force; return $true
}

# ---- temporary 60 Hz while the game runs (a 144 Hz laptop paces 30/60 fps unevenly): switch, and restore the display's own mode after
if (-not ('VcDisplay' -as [type])) {
    Add-Type -TypeDefinition @"
using System; using System.Runtime.InteropServices;
public static class VcDisplay {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Ansi)]
  public struct DEVMODE { [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName; public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra; public int dmFields;
    public int dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput; public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
    [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName; public short dmLogPixels; public int dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency, dmICMMethod, dmICMIntent, dmMediaType, dmDitherType, dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight; }
  [DllImport("user32.dll", CharSet = CharSet.Ansi)] static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
  [DllImport("user32.dll", CharSet = CharSet.Ansi)] static extern int ChangeDisplaySettings(ref DEVMODE dm, int flags);
  public static int Current() { DEVMODE dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE)); return EnumDisplaySettings(null, -1, ref dm) ? dm.dmDisplayFrequency : 0; }
  public static bool Set(int hz) { DEVMODE dm = new DEVMODE(); dm.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE)); if (!EnumDisplaySettings(null, -1, ref dm)) return false; dm.dmDisplayFrequency = hz; dm.dmFields = 0x400000; return ChangeDisplaySettings(ref dm, 0) == 0; }
}
"@
}
# returns the refresh rate to restore (0: nothing was changed: the display is not above 65 Hz or the switch failed)
function Set-VcTemporaryHz([int]$Hz = 60) {
    $was = [VcDisplay]::Current()
    if ($was -gt 65 -and [VcDisplay]::Set($Hz)) { return $was }
    return 0
}
function Restore-VcHz([int]$Was) { if ($Was -gt 0) { [void][VcDisplay]::Set($Was) } }

# ---- the game's launch environment: AMER's tuned defaults (what AmerLauncher sets, proven on the owner's PC) and the launch options of Tools > Launch options (config\vicecity.ini).
# A pure function so it can be tested: it RETURNS the variables, start-game.ps1 sets them.
#   $Cfg   config\vicecity.ini as a hashtable;  $CardMb the card's memory;  $Nvidia whether it is an NVIDIA card;  $Cores logical processors;  $FreeGb free space of the drive;  $RamGb;  $Warmup the cache build
function Get-VcLaunchEnvironment([hashtable]$Cfg, [int64]$CardMb, [bool]$Nvidia, [int]$Cores, [int]$FreeGb, [int]$RamGb, [bool]$Warmup, [bool]$Rt = $true) {
    $e = [ordered]@{}
    $yes = { param($k) "$($Cfg[$k])" -eq 'yes' }
    $e['MIMALLOC_PURGE_DELAY'] = '10'
    $e['VICECITY_DSTORAGE_CACHE_GB'] = if ($FreeGb -ge 18) { '12' } elseif ($FreeGb -ge 12) { '4' } elseif ($FreeGb -ge 9) { '3' } else { '0' }
    $e['VICECITY_DSTORAGE_WORKERS'] = [string][Math]::Max(2, [Math]::Min(4, [int][Math]::Floor($Cores / 3)))
    $e['VICECITY_DSTORAGE_STAGING_MB'] = '32'
    $e['VICECITY_KEEP_WORLD_LOAD'] = '1'
    $e['VICECITY_XMA_PRIORITY'] = '1'
    $e['VICECITY_TITLE_WATCHDOG'] = '0'
    $e['VICECITY_SEND_AS_PREPARED'] = '0'
    $e['VICECITY_HOST_FLOAT'] = '1'
    $e['VICECITY_DRIVER_CACHE_QUIET'] = '1'
    $e['VICECITY_ASYNC_RESIDENT'] = '1'
    $e['VICECITY_PRESENT_QUEUE'] = if ($Nvidia) { '1' } else { '0' }
    $vram = "$($Cfg['vram_optimization'])"; if (-not $vram) { $vram = 'auto' }
    $small = ($vram -eq 'yes') -or ($vram -eq 'auto' -and $CardMb -gt 0 -and $CardMb -le 6800)
    # TIER_A_TUNE is the ray-tracing tune (BVH distances, GI): on a card without hardware ray tracing (GTX 16xx, 4 GB) it ended in a GPU device removal (0x887A0006) in the first minute (13 Dec 2026, GTX 1650), so only a card with ray tracing gets it. UI_HALF is safe everywhere.
    if ($small) { if ($Rt) { $e['VICECITY_TIER_A_TUNE'] = '1' }; $e['VICECITY_UI_HALF'] = '1' } else { $e['VICECITY_UI_HALF'] = '0' }
    if (& $yes 'no_tearing') { $e['VICECITY_NO_TEARING'] = '1' }
    if (& $yes 'hdr') { $e['VICECITY_HDR'] = '1' }
    if (& $yes 'water_alias_fix') { $e['VICECITY_TILED_STRICT_ALIAS'] = '1' }
    $af = 0; if ([int]::TryParse("$($Cfg['force_af'])", [ref]$af) -and $af -gt 0) { $e['VICECITY_FORCE_AF'] = "$af" }
    $preset = "$($Cfg['dlss_preset'])"; if ($preset -and $preset -ne 'default') { $e['VICECITY_DLSS_PRESET'] = $preset }
    if ($Warmup) { $e['VICECITY_CORES'] = 'free'; $e['VICECITY_PRELOAD_THREADS'] = [string][Math]::Max(2, [Math]::Min($(if ($RamGb -le 12) { 4 } elseif ($RamGb -le 16) { 8 } else { 16 }), $Cores - 2)) }
    $e
}

# Which runtime a card gets. The unified runtime (AMER's graphics core) has no working path for a card WITHOUT hardware ray tracing yet:
# on a GTX 1650 it removes the GPU device within a minute in most runs (13 Dec 2026, measured 17 of 20 runs). The runtime of before the
# merge (bin\legacy\, shipped with the release) has that path and runs the card stably, so a card without ray tracing gets it.
#   $Cfg['runtime']: auto (default), unified, legacy.   Returns 'legacy' or 'unified'; 'legacy' only when bin\legacy\vicecity.exe exists.
function Get-VcRuntimeChoice([hashtable]$Cfg, [string]$CardName, [bool]$LegacyExists) {
    if (-not $LegacyExists) { return 'unified' }
    $mode = "$($Cfg['runtime'])".Trim().ToLower(); if (-not $mode) { $mode = 'auto' }
    if ($mode -eq 'legacy') { return 'legacy' }
    if ($mode -eq 'unified') { return 'unified' }
    if ($CardName -match 'GTX|GeForce GT\b|\bMX\d|\bRX\s*[45]\d{2}\b|\bRX\s*5\d{3}\b|Vega|Radeon R[579]\b|Intel.*(UHD|\bHD\b|Iris)') { return 'legacy' }
    return 'unified'
}