# test-launcher.ps1: unit tests for the launcher's shared logic (launcher\vc-profiles.ps1) and the vendor-aware setup report.
# No window, no game, no GPU needed. Prints PASS/FAIL lines and "N failure(s)"; exit code 0 = all passed.
#   powershell -File tools\test-launcher.ps1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot
. (Join-Path $here 'launcher\vc-config.ps1')
. (Join-Path $here 'launcher\vc-profiles.ps1')
. (Join-Path $here 'launcher\vc-detail.ps1')
$fail = 0
function Check([string]$what, $got, $want) {
    if ("$got" -eq "$want") { "PASS  $what" } else { "FAIL  $what : got [$got] want [$want]"; $script:fail++ }
}

# vendor from the PCI id the program reports, else from the name
Check 'pci 0x10de = NVIDIA' (Get-VcVendor 'x' '0x10de') 'NVIDIA'
Check 'pci 0x1002 = AMD' (Get-VcVendor 'x' '0x1002') 'AMD'
Check 'pci 0x8086 = Intel' (Get-VcVendor 'x' '0x8086') 'Intel'
Check 'pci id wins over the name' (Get-VcVendor 'NVIDIA GeForce RTX 3050' '0x1002') 'AMD'
Check 'name: GeForce' (Get-VcVendor 'GeForce GTX 1650') 'NVIDIA'
Check 'name: Radeon' (Get-VcVendor 'AMD Radeon RX 580') 'AMD'
Check 'name: Arc' (Get-VcVendor 'Intel(R) Arc(TM) B580 Graphics') 'Intel'
Check 'name: UHD' (Get-VcVendor 'Intel(R) UHD Graphics 630') 'Intel'
Check 'name: unknown' (Get-VcVendor 'Apple M2 GPU') 'Other'

# RTX detection and the upscaler files each PC needs (same rule as start-game.ps1: DLSS on RTX, FSR on everything else)
$rtx = New-VcCard 0 'NVIDIA GeForce RTX 3050' 6002 '0x10de'
$gtx = New-VcCard 1 'NVIDIA GeForce GTX 1650' 3935 '0x10de'
$amd = New-VcCard 0 'AMD Radeon RX 6700 XT' 12288 '0x1002'
$arc = New-VcCard 0 'Intel(R) Arc(TM) A750 Graphics' 8192 '0x8086'
$mac = New-VcCard 0 'Apple M2 GPU' 8192 ''
Check 'RTX 3050 is RTX' $rtx.Rtx $true
Check 'GTX 1650 is not RTX' $gtx.Rtx $false
Check 'RTX only: dlss' ((Get-VcRequiredUpscalers @($rtx)) -join ',') 'dlss'
Check 'GTX only: fsr' ((Get-VcRequiredUpscalers @($gtx)) -join ',') 'fsr'
Check 'AMD only: fsr (no DLSS files demanded)' ((Get-VcRequiredUpscalers @($amd)) -join ',') 'fsr'
Check 'Intel only: fsr' ((Get-VcRequiredUpscalers @($arc)) -join ',') 'fsr'
Check 'unknown vendor: fsr' ((Get-VcRequiredUpscalers @($mac)) -join ',') 'fsr'
Check 'RTX + GTX (this PC): dlss and fsr' ((Get-VcRequiredUpscalers @($rtx, $gtx)) -join ',') 'dlss,fsr'
Check 'no card known: both' ((Get-VcRequiredUpscalers @()) -join ',') 'dlss,fsr'

# notes name the right DLLs
Check 'RTX note names DLSS' ((Get-VcVendorNote $rtx) -match 'DLSS') $true
Check 'AMD note names FSR' ((Get-VcVendorNote $amd) -match 'FSR') $true
Check 'Intel note says early support' ((Get-VcVendorNote $arc) -match 'early') $true
Check 'unknown note says untested' ((Get-VcVendorNote $mac) -match 'untested') $true

# presets by video memory
Check 'preset 3935 MB = Low' (Get-VcSuggestedPreset $gtx) 'Low'
Check 'preset 6002 MB = Medium' (Get-VcSuggestedPreset $rtx) 'Medium'
Check 'preset 12288 MB = High' (Get-VcSuggestedPreset $amd) 'High'
Check 'preset 8192 MB = Medium' (Get-VcSuggestedPreset $arc) 'Medium'
Check 'mode: best card 12 GB = X' (Get-VcSuggestedMode @($amd, $gtx)) 'X'
Check 'mode: best card 6 GB = S' (Get-VcSuggestedMode @($rtx, $gtx)) 'S'

# profiles: add, replace by name, read back (temporary file)
$store = Join-Path ([IO.Path]::GetTempPath()) ('vc-test-' + [guid]::NewGuid().ToString('N') + '.json')
$p = Add-VcProfile $store '' 'S' 'Low' $gtx
Check 'profile gets a default name' $p.name 'Series S Low - NVIDIA GeForce GTX 1650'
$p2 = Add-VcProfile $store 'mine' 'X' 'High' $amd
$p3 = Add-VcProfile $store 'mine' 'S' 'Medium' $rtx
$db = Get-VcProfiles $store
Check 'same name replaces: 2 profiles' $db.profiles.Count 2
Check 'last used is the newest' $db.last 'mine'
Check 'replaced profile has the new preset' (($db.profiles | Where-Object { $_.name -eq 'mine' }).preset) 'Medium'
$threw = $false; try { Add-VcProfile $store 'bad' 'Z' 'Low' $gtx | Out-Null } catch { $threw = $true }
Check 'a wrong mode is refused' $threw $true
$threw = $false; try { Add-VcProfile $store 'bad' 'S' 'Ultra' $gtx | Out-Null } catch { $threw = $true }
Check 'a wrong preset is refused' $threw $true
Remove-Item $store -ErrorAction SilentlyContinue
Check 'no list yet: empty' ((Get-VcProfiles (Join-Path ([IO.Path]::GetTempPath()) 'vc-no-such.json')).profiles.Count) 0

# game folder test
Check 'game folder: empty text' ((Test-VcGameFolder '').Ok) $false
Check 'game folder: no such folder' ((Test-VcGameFolder 'C:\no\such\folder').Ok) $false
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('vc-game-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory "$tmp\inner" | Out-Null
Check 'game folder: not there' ((Test-VcGameFolder $tmp).Ok) $false
Set-Content "$tmp\inner\game_scarlett_master.exe" 'x'
Check 'game folder: one level down is explained' ((Test-VcGameFolder $tmp).Message -match 'one folder deeper') $true
Check 'game folder: the right folder is accepted' ((Test-VcGameFolder "$tmp\inner").Ok) $true
Remove-Item $tmp -Recurse -Force

# setup report per PC (setup.ps1 -Check -PretendCard): only the DLLs the cards use are asked for
$setup = Join-Path $here 'launcher\setup.ps1'
foreach ($case in @(@('AMD Radeon RX 6700 XT', 'not needed  bin\dlss'), @('NVIDIA GeForce RTX 4070', 'not needed  bin\fsr'), @('Intel(R) Arc(TM) A750 Graphics', 'not needed  bin\dlss'))) {
    $out = (& powershell -NoProfile -ExecutionPolicy Bypass -File $setup -Check -PretendCard $case[0] 2>&1 | ForEach-Object { "$_" }) -join "`n"
    Check "setup report for [$($case[0])] says '$($case[1])'" ($out -match [regex]::Escape($case[1])) $true
}

# detail sets (Potato, SmallCard): valid against the real settings.ini, applied, left alone when hand-set, put back
$realIni = Get-ChildItem (Join-Path (Split-Path $here -Parent) 'Game\Player Data') -Filter settings.ini -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
if ($realIni) {
    $realLines = Get-Content $realIni.FullName
    foreach ($n in 'Potato', 'SmallCard') {
        $p = Test-VcDetailSet (Get-VcDetailSet $n) $realLines
        Check "detail set $n is valid against the real settings.ini (keys exist, values allowed)" $p.Count 0
    }
    $bad = Test-VcDetailSet ([ordered]@{ object_detail_distance = '0.2'; no_such_key = 'x' }) $realLines
    Check 'a value the file does not allow and a missing key are both found' $bad.Count 2
}
$ini = @(
    '; Object detail distance. x', '; Values: default, 0.25, 0.5, 0.75, 1, 1.5, 2, 4. Takes effect at once.', 'object_detail_distance = default', '',
    '; Small object cull size. x', '; Values: default, 0, 0.5, 1, 2, 4. Takes effect at once.', 'small_cull_threshold = default', '',
    '; Vehicle detail bias. x', '; Values: default, -1, -0.5, 0, 0.5, 1. Takes effect at once.', 'vehicle_lod_bias = default', '',
    '; Grass. x', '; Values: default, 0.25, 0.5, 0.75, 1, 1.5, 2, 4. Takes effect at once.', 'grass_lod = default', '',
    '; HD vehicles. x', '; Values: default, 0, 1, 2, 3, 4, 6, 8. Takes effect at once.', 'vehicle_hd_count = default', '',
    '; Local shadows. x', '; Values: default, low, medium, high, ultra. Takes effect at once.', 'local_shadow_quality = default'
)
Check 'allowed values are read from the comment' ((Get-VcAllowedValues $ini 'small_cull_threshold') -join ',') 'default,0,0.5,1,2,4'
$pot = Get-VcDetailLines $ini @('Potato')
Check 'Potato: object distance 0.25' ($pot -contains 'object_detail_distance = 0.25') $true
Check 'Potato: small cull 4' ($pot -contains 'small_cull_threshold = 4') $true
Check 'Potato: vehicle bias 1' ($pot -contains 'vehicle_lod_bias = 1') $true
Check 'Potato: local shadows low' ($pot -contains 'local_shadow_quality = low') $true
Check 'Potato leaves the comment lines alone' (@($pot | Where-Object { $_.StartsWith(';') }).Count) (@($ini | Where-Object { $_.StartsWith(';') }).Count)
$back = Get-VcDetailLines $pot @()
Check 'asking for nothing puts every key back to default' (($back -join "`n") -eq ($ini -join "`n")) $true
$hand = $ini.Clone(); $hand[2] = 'object_detail_distance = 1.5'
$potHand = Get-VcDetailLines $hand @('Potato')
Check 'a hand-set value is not overwritten' ($potHand -contains 'object_detail_distance = 1.5') $true
Check 'a hand-set value is not reset when the set is off' ((Get-VcDetailLines $hand @()) -contains 'object_detail_distance = 1.5') $true
$both = Get-VcDetailLines $ini @('Potato', 'SmallCard')
Check 'both sets: the more aggressive object distance (Potato 0.25) wins' ($both -contains 'object_detail_distance = 0.25') $true
$smallOnly = Get-VcDetailLines $both @('SmallCard')
Check 'Potato off, SmallCard on: Potato-only keys back to default' ($smallOnly -contains 'small_cull_threshold = default' -and $smallOnly -contains 'vehicle_lod_bias = default') $true
Check 'Potato off, SmallCard on: a key both sets lowered keeps the SmallCard-wanted state' ($smallOnly -contains 'vehicle_hd_count = 1') $true
$tmpDir = Join-Path ([IO.Path]::GetTempPath()) ('vc-detail-' + [guid]::NewGuid().ToString('N')); New-Item -ItemType Directory "$tmpDir\card" | Out-Null
Set-Content "$tmpDir\card\settings.ini" $ini
Check 'Set-VcDetail changes the file' (Set-VcDetail $tmpDir @('Potato')) 1
Check 'Set-VcDetail a second time changes nothing' (Set-VcDetail $tmpDir @('Potato')) 0
Check 'Set-VcDetail with no set restores the file' (Set-VcDetail $tmpDir @()) 1
Check 'the file is as it was' ((Get-Content "$tmpDir\card\settings.ini") -join "`n") ($ini -join "`n")
Remove-Item $tmpDir -Recurse -Force
$threw = $false; try { Get-VcDetailSet 'Nope' | Out-Null } catch { $threw = $true }
Check 'an unknown set name is refused' $threw $true
# support preflight: can this card run the game (mesh shaders + SV_Barycentrics)? judged by name
$cases = @(
    @('NVIDIA GeForce RTX 3050', 'Supported'), @('NVIDIA GeForce GTX 1650', 'Supported'), @('NVIDIA GeForce GTX 1660 SUPER', 'Supported'),
    @('NVIDIA GeForce RTX 4070 SUPER', 'Supported'), @('NVIDIA GeForce RTX 5090', 'Supported'),
    @('NVIDIA GeForce GTX 1060 6GB', 'Unsupported'), @('NVIDIA GeForce GTX 1080 Ti', 'Unsupported'), @('NVIDIA GeForce GTX 1050 Ti', 'Unsupported'),
    @('NVIDIA GeForce GTX 980', 'Unsupported'), @('NVIDIA TITAN X (Pascal)', 'Unsupported'),
    @('AMD Radeon RX 580 Series', 'Unsupported'), @('AMD Radeon RX 480', 'Unsupported'), @('AMD Radeon RX 570', 'Unsupported'),
    @('AMD Radeon RX 5700 XT', 'Unsupported'), @('AMD Radeon RX 5500 XT', 'Unsupported'), @('AMD Radeon(TM) Vega 8 Graphics', 'Unsupported'),
    @('AMD Radeon RX Vega 64', 'Unsupported'), @('AMD Radeon VII', 'Unsupported'),
    @('AMD Radeon RX 6600', 'Supported'), @('AMD Radeon RX 6700 XT', 'Supported'), @('AMD Radeon RX 7800 XT', 'Supported'), @('AMD Radeon RX 9070 XT', 'Supported'),
    @('Intel(R) Arc(TM) A750 Graphics', 'Supported'), @('Intel(R) Arc(TM) B580 Graphics', 'Supported'),
    @('Intel(R) UHD Graphics 630', 'Unsupported'), @('Intel(R) Iris(R) Xe Graphics', 'Unsupported'), @('Intel(R) HD Graphics 4600', 'Unsupported'),
    @('Apple M2 GPU', 'Unknown'), @('Some Future Card', 'Unknown')
)
foreach ($c in $cases) { Check "support: $($c[0]) = $($c[1])" ((Get-VcSupport ([pscustomobject]@{ Name = $c[0] })).Level) $c[1] }
Check 'an unsupported card gets a NOT SUPPORTED note' ((Get-VcSupportNote ([pscustomobject]@{ Name = 'NVIDIA GeForce GTX 1060' })) -match '^NOT SUPPORTED') $true
Check 'a supported card gets no note' (Get-VcSupportNote $rtx) ''
Check 'an unknown card gets the "checked at start" note' ((Get-VcSupportNote $mac) -match 'checks it at start') $true
$out = (& powershell -NoProfile -ExecutionPolicy Bypass -File $setup -Check -PretendCard 'NVIDIA GeForce GTX 1060 6GB' 2>&1 | ForEach-Object { "$_" }) -join "`n"
Check 'setup report warns about an unsupported card' ($out -match 'WARNING\s+NVIDIA GeForce GTX 1060 6GB: NOT SUPPORTED') $true
Check 'the warning does not turn setup into NOT READY by itself' ($out -match 'READY\.') $true
# CPU tier and storage notes
foreach ($c in @(@(0, 'unknown'), @(4, 'low (8 threads or fewer)'), @(8, 'low (8 threads or fewer)'), @(12, 'mid (6 cores class)'), @(16, 'high (8 cores class)'), @(24, 'very high (12 cores or more)'), @(32, 'very high (12 cores or more)'))) {
    Check "cpu tier: $($c[0]) threads = $($c[1])" (Get-VcCpuTier $c[0]) $c[1]
}
$cpuNow = Get-VcCpu
Check 'the live CPU probe finds threads' ($cpuNow.Threads -gt 0) $true
Check 'the live CPU probe names a tier' ($cpuNow.Tier -ne 'unknown') $true
Check 'storage note: HDD warns' ((Get-VcStorageNote 'HDD' 'the game') -match '^WARNING: the game is on a hard disk') $true
Check 'storage note: SSD says nothing' (Get-VcStorageNote 'SSD' 'the game') ''
Check 'storage note: Unknown says nothing' (Get-VcStorageNote 'Unknown' 'the game') ''
Check 'a drive that does not exist is Unknown, not an error' (Get-VcStorageType 'Q:\no\such\folder') 'Unknown'
$here2 = (Get-VcStorageType $here)
Check 'the live storage probe answers SSD, HDD or Unknown for the program folder' ($here2 -in 'SSD', 'HDD', 'Unknown') $true
foreach ($drv in (Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -match '^[A-Z]:\\$' })) {
    $ty = Get-VcStorageType $drv.Root
    $pd = try { $dn = (Get-Partition -DriveLetter $drv.Name -ErrorAction Stop | Get-Disk).Number; (Get-PhysicalDisk | Where-Object { $_.DeviceId -eq "$dn" }).MediaType } catch { '' }
    if ($pd -in 'SSD', 'HDD') { Check "storage probe agrees with Windows for $($drv.Name): ($pd)" $ty $pd }
}
# free space note
Check 'free space: 5 GB warns' ((Get-VcFreeSpaceNote 5 'the caches') -match '^WARNING: only 5 GB free') $true
Check 'free space: 14.9 GB warns' ((Get-VcFreeSpaceNote 14.9 'the caches') -match '^WARNING') $true
Check 'free space: 15 GB is fine' (Get-VcFreeSpaceNote 15 'the caches') ''
Check 'free space: 200 GB is fine' (Get-VcFreeSpaceNote 200 'the caches') ''
Check 'free space: unknown (-1) says nothing' (Get-VcFreeSpaceNote -1 'the caches') ''
Check 'the live free-space probe answers a positive number for the program folder' ((Get-VcFreeSpaceGb $here) -gt 0) $true
Check 'a drive that does not exist gives -1' (Get-VcFreeSpaceGb 'Q:\no\such') (-1)
# page file: how big it should be so that RAM + page file = 64 GB (the game asks for 20-35 GB, measured 12 Dec 2026)
Check 'page file: 32 GB RAM + 16 GB file needs 32 GB' (Get-VcPageFileNeedGB 32 16) 32
Check 'page file: 32 GB RAM + 32 GB file is enough' (Get-VcPageFileNeedGB 32 32) 0
Check 'page file: 16 GB RAM + 8 GB file needs 48 GB' (Get-VcPageFileNeedGB 16 8) 48
Check 'page file: 64 GB RAM needs none' (Get-VcPageFileNeedGB 64 0) 0
Check 'page file: 128 GB RAM needs none' (Get-VcPageFileNeedGB 128 0) 0
Check 'page file: 31.9 GB shown RAM is rounded (32)' (Get-VcPageFileNeedGB 31.9 0) 32
$m = Get-VcMemory
Check 'memory report has the free-memory and advice fields' ($m.FreeGB -gt 0 -and $null -ne $m.NeedPageFileGB -and $null -ne $m.Advice -and $null -ne $m.HeadroomWarn) $true
Check 'memory advice appears exactly when a bigger page file is needed' ([bool]$m.Advice) ($m.NeedPageFileGB -gt 0)
$pf = (& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here 'launcher\set-pagefile.ps1') -Check 2>&1 | Out-String)
Check 'set-pagefile.ps1 -Check reports and changes nothing' ($pf -match 'memory now' -and ($pf -match 'check only: nothing changed' -or $pf -match 'nothing to do')) $true
# profile editor: set (edit/rename), remove, export, import
$ps = Join-Path ([IO.Path]::GetTempPath()) ('vc-prof-test-' + [guid]::NewGuid().ToString('N') + '.json'); $px = "$ps.export.json"
try {
    $cardA = New-VcCard 0 'NVIDIA GeForce RTX 3050' 6144 '0x10de'; $cardB = New-VcCard 1 'NVIDIA GeForce GTX 1650' 4096 '0x10de'
    $null = Add-VcProfile $ps 'One' 'S' 'Medium' $cardA; $null = Add-VcProfile $ps 'Two' 'S' 'Low' $cardB
    $null = Set-VcProfile $ps 'One' 'Uno' 'X' 'High' $cardA
    $d = Get-VcProfiles $ps; $u = $d.profiles | Where-Object { $_.name -eq 'Uno' }
    Check 'profile editor: a profile can be changed and renamed' "$($u.mode)|$($u.preset)|$(@($d.profiles).Count)" 'X|High|2'
    $null = Set-VcProfile $ps 'Two' 'Duo' 'S' 'Low' $cardB; $dl = (Get-VcProfiles $ps).last; $null = Set-VcProfile $ps 'Duo' 'Two' 'S' 'Low' $cardB
    Check 'profile editor: the last-used name follows a rename' $dl 'Duo'
    $thrown = try { $null = Set-VcProfile $ps 'Uno' 'Two' 'S' 'Low' $cardA; $false } catch { $true }
    Check 'profile editor: a name used by another profile is refused' $thrown $true
    $thrown = try { $null = Set-VcProfile $ps 'Uno' 'Uno' 'Q' 'Low' $cardA; $false } catch { $true }
    Check 'profile editor: a bad mode is refused' $thrown $true
    Check 'export writes the profiles' (Export-VcProfiles $ps $px) 2
    $r = Import-VcProfiles $ps $px
    $d = Get-VcProfiles $ps
    $imp = @($d.profiles | Where-Object { $_.name -like '*imported*' }).Count
    Check 'import of the same file adds both, renamed, nothing replaced' ("{0}|{1}|{2}" -f $r.Added, @($d.profiles).Count, $imp) '2|4|2'
    '{"profiles":[{"name":"Bad","mode":"Z","preset":"Low"},{"name":"","mode":"S"},{"name":"Good","mode":"S"}]}' | Set-Content $px -Encoding UTF8
    $r = Import-VcProfiles $ps $px
    $good = @((Get-VcProfiles $ps).profiles | Where-Object { $_.name -eq 'Good' })[0].preset
    Check 'import skips bad entries and says why (preset defaults to Medium)' ("{0}|{1}|{2}" -f $r.Added, $r.Skipped.Count, $good) '1|2|Medium'
    Check 'import of a missing file reports it' (Import-VcProfiles $ps 'Q:\none.json').Skipped.Count 1
    'not json' | Set-Content $px
    Check 'import of a non-JSON file reports it' (Import-VcProfiles $ps $px).Added 0
    Remove-VcProfile $ps 'Uno'
    $d = Get-VcProfiles $ps
    $gone = @($d.profiles | Where-Object { $_.name -eq 'Uno' }).Count
    Check 'remove deletes one profile and moves the last-used name' ("{0}|{1}" -f $gone, ($d.last -ne 'Uno')) '0|True'
} finally { Remove-Item $ps, $px -ErrorAction SilentlyContinue }
"$fail failure(s)"
exit $(if ($fail) { 1 } else { 0 })
