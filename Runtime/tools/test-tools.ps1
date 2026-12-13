# test-tools.ps1: tests of launcher\vc-tools.ps1 with no network and no administrator: the downloader is replaced by local files, the registry key is a temporary one.
#   powershell -File tools\test-tools.ps1       prints PASS/FAIL lines and "<n> failure(s)"
$ErrorActionPreference = 'Continue'
$here = Split-Path -Parent $PSScriptRoot
. (Join-Path $here 'launcher\vc-config.ps1'); . (Join-Path $here 'launcher\vc-tools.ps1')
$fail = 0
function Check([string]$Name, $Got, $Want) { if ("$Got" -eq "$Want") { "PASS  $Name" } else { "FAIL  $Name : got [$Got] want [$Want]"; $script:fail++ } }
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('vc-tools-test-' + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory $tmp | Out-Null
try {
    # --- the pinned list is complete and sane
    $items = @(Get-VcUpscalerItems); $sl = @(Get-VcStreamlineItems)
    Check 'DLSS, FSR and Streamline items are listed (2 + 4 + 7 files)' "$($items.Count)|$($sl.Count)" '6|7'
    Check 'every pinned hash is a 64-digit SHA-256' (@(($items + $sl) | Where-Object { $_.Sha256 -notmatch '^[0-9A-F]{64}$' }).Count) 0
    Check 'URLs are the vendors'' own GitHub, pinned to a commit or a release' (@($items | Where-Object { $_.Url -notmatch '^https://github\.com/(NVIDIA|GPUOpen-LibrariesAndSDKs)/.+/raw/[0-9a-f]{40}/' }).Count) 0

    # --- offline install: serve a fake file whose hash we pin by replacing the item list
    $bin = Join-Path $tmp 'bin'
    $good = Join-Path $tmp 'good.bin'; 'the real file' | Set-Content $good; $goodSha = Get-VcSha256 $good
    $bad = Join-Path $tmp 'bad.bin'; 'a tampered file' | Set-Content $bad
    function Get-VcUpscalerItems { @([pscustomobject]@{ Group = 'Dlss'; Url = 'test://good'; Dir = 'dlss'; Name = 'nvngx_dlss.dll'; Sha256 = $goodSha }) }
    $script:serve = $good
    $script:VcDownload = { param($u, $p) Copy-Item $script:serve $p }
    $n = Install-VcUpscalerFiles -Dlss -Bin $bin
    Check 'a matching download is written into bin\dlss' "$n|$(Test-Path (Join-Path $bin 'dlss\nvngx_dlss.dll'))" '1|True'
    $n = Install-VcUpscalerFiles -Dlss -Bin $bin
    Check 'a file that already matches is not downloaded again' $n 0
    Remove-Item (Join-Path $bin 'dlss\nvngx_dlss.dll') -Force
    $script:serve = $bad
    $threw = $false; try { Install-VcUpscalerFiles -Dlss -Bin $bin | Out-Null } catch { $threw = $true }
    Check 'a download with the wrong SHA-256 throws and installs nothing' "$threw|$(Test-Path (Join-Path $bin 'dlss\nvngx_dlss.dll'))" 'True|False'
    $st = @(Get-VcUpscalerStatus -Bin $bin | Where-Object { $_.Group -eq 'Dlss' })
    Check 'status lists the DLSS file as missing' "$($st[0].Present)|$($st[0].Verified)" 'False|False'

    # --- shader cache
    $cache = Join-Path $tmp 'cache'; foreach ($d in 'shaders', 'pipelines', 'images') { New-Item -ItemType Directory -Force (Join-Path $cache $d) | Out-Null; 'x' | Set-Content (Join-Path $cache "$d\a.bin") }
    $n = Clear-VcShaderCache $cache
    Check 'Clear-VcShaderCache removes shaders and pipelines, keeps images' "$n|$(Test-Path (Join-Path $cache 'shaders'))|$(Test-Path (Join-Path $cache 'pipelines'))|$(Test-Path (Join-Path $cache 'images\a.bin'))" '2|False|False|True'

    # --- settings backup
    $ini = Join-Path $tmp 'settings.ini'; 'upscaler = off' | Set-Content $ini
    Check 'the first backup is made' (Backup-VcSettings $ini) True
    'upscaler = dlss' | Set-Content $ini
    Check 'a second backup does not overwrite the first' (Backup-VcSettings $ini) False
    Check 'restore brings the first one back' "$(Restore-VcSettingsBackup $ini)|$((Get-Content $ini).Trim())" 'True|upscaler = off'

    # --- GPU preference in a temporary key
    $script:VcGpuPrefKey = 'HKCU:\Software\ViceCityTest\UserGpuPreferences'
    $exe = Join-Path $tmp 'vicecity.exe'; 'x' | Set-Content $exe
    Check 'no preference to start with' (Test-VcHighPerfGpu $exe) False
    Set-VcHighPerfGpu $exe
    Check 'Set-VcHighPerfGpu writes GpuPreference=2' (Test-VcHighPerfGpu $exe) True
    Remove-VcHighPerfGpu $exe; Check 'and it can be removed again' (Test-VcHighPerfGpu $exe) False
    Remove-Item 'HKCU:\Software\ViceCityTest' -Recurse -Force -ErrorAction SilentlyContinue

    # --- the shader heap only takes 1024 or 2048
    $threw = $false; try { Set-VcShaderHeap -Mb 777 -NoElevate | Out-Null } catch { $threw = $true }
    Check 'a shader heap other than 1024 / 2048 is refused' $threw True

    # --- the launch environment: AMER's tuned defaults and the options
    $e = Get-VcLaunchEnvironment @{} 6144 $true 12 100 32 $false
    Check 'defaults: async residency, host float, XMA priority, no watchdog, send-as-prepared off' "$($e['VICECITY_ASYNC_RESIDENT'])$($e['VICECITY_HOST_FLOAT'])$($e['VICECITY_XMA_PRIORITY'])$($e['VICECITY_TITLE_WATCHDOG'])$($e['VICECITY_SEND_AS_PREPARED'])" '11100'
    Check 'DirectStorage cache by free space (100 GB -> 12), workers by cores (12 -> 4)' "$($e['VICECITY_DSTORAGE_CACHE_GB'])|$($e['VICECITY_DSTORAGE_WORKERS'])" '12|4'
    Check 'a 6 GB card gets the VRAM optimisation on auto' "$($e['VICECITY_TIER_A_TUNE'])|$($e['VICECITY_UI_HALF'])" '1|1'
    $e = Get-VcLaunchEnvironment @{ vram_optimization = 'yes' } 3935 $true 12 100 16 $false $false
    Check 'a card without ray tracing (GTX 1650, 4 GB) gets UI half but never the ray-tracing tune (it removed the GPU device)' "$($e.Contains('VICECITY_TIER_A_TUNE'))|$($e['VICECITY_UI_HALF'])" 'False|1'
    $e = Get-VcLaunchEnvironment @{} 12288 $true 8 10 16 $false
    Check 'a 12 GB card does not (UI half off), 10 GB free -> cache 3, 8 cores -> 2 workers' "$($e.Contains('VICECITY_TIER_A_TUNE'))|$($e['VICECITY_UI_HALF'])|$($e['VICECITY_DSTORAGE_CACHE_GB'])|$($e['VICECITY_DSTORAGE_WORKERS'])" 'False|0|3|2'
    $e = Get-VcLaunchEnvironment @{ vram_optimization = 'yes'; no_tearing = 'yes'; hdr = 'yes'; water_alias_fix = 'yes'; force_af = '8'; dlss_preset = 'K' } 12288 $false 8 1 16 $false
    Check 'the options become switches (VRAM yes, no tearing, HDR, water fix, AF 8, DLSS preset K, no present queue off NVIDIA)' "$($e['VICECITY_TIER_A_TUNE'])$($e['VICECITY_NO_TEARING'])$($e['VICECITY_HDR'])$($e['VICECITY_TILED_STRICT_ALIAS'])|$($e['VICECITY_FORCE_AF'])|$($e['VICECITY_DLSS_PRESET'])|$($e['VICECITY_PRESENT_QUEUE'])|$($e['VICECITY_DSTORAGE_CACHE_GB'])" '1111|8|K|0|0'
    $e = Get-VcLaunchEnvironment @{} 8192 $true 8 50 16 $true
    Check 'a cache build uses free cores and a thread count by RAM (16 GB -> 8, capped by cores - 2 = 6)' "$($e['VICECITY_CORES'])|$($e['VICECITY_PRELOAD_THREADS'])" 'free|6'

    # --- which runtime a card gets (the pre-merge runtime for a card without ray tracing, when bin\legacy exists)
    Check 'GTX 1650 gets the legacy runtime on auto' (Get-VcRuntimeChoice @{} 'NVIDIA GeForce GTX 1650' $true) 'legacy'
    Check 'RTX 3050 gets the unified runtime on auto' (Get-VcRuntimeChoice @{} 'NVIDIA GeForce RTX 3050' $true) 'unified'
    Check 'RX 6600 and Arc get the unified runtime, RX 580 and Vega the legacy one' ((Get-VcRuntimeChoice @{} 'AMD Radeon RX 6600' $true) + '|' + (Get-VcRuntimeChoice @{} 'Intel(R) Arc(TM) A750' $true) + '|' + (Get-VcRuntimeChoice @{} 'AMD Radeon RX 580' $true) + '|' + (Get-VcRuntimeChoice @{} 'AMD Radeon RX Vega 56' $true)) 'unified|unified|legacy|legacy'
    Check 'without bin\legacy every card gets the unified runtime' (Get-VcRuntimeChoice @{} 'NVIDIA GeForce GTX 1650' $false) 'unified'
    Check 'config runtime = unified / legacy overrides the card' ((Get-VcRuntimeChoice @{ runtime = 'unified' } 'NVIDIA GeForce GTX 1650' $true) + '|' + (Get-VcRuntimeChoice @{ runtime = 'legacy' } 'NVIDIA GeForce RTX 3050' $true)) 'unified|legacy'

    # --- the display helper is there and reads a plausible rate
    $hz = [VcDisplay]::Current(); Check 'the display refresh rate reads (30 to 500 Hz)' ($hz -ge 30 -and $hz -le 500) True
} finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
"$fail failure(s)"
if ($fail) { exit 1 }