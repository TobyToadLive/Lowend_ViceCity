# vc-profiles.ps1: what the console launcher (play.ps1) and the window wizard (wizard.ps1) share. Dot-source it:
#   . "$PSScriptRoot\vc-profiles.ps1"
# Graphics cards, saved profiles (Data\profiles.json), the preset suggestion, the game-folder test and the setup report.
# It only reads and writes Data\profiles.json and (through vc-config.ps1) config\vicecity.ini. It never touches the game files.

# Who made the card: from the PCI vendor id the program reports (0x10de NVIDIA, 0x1002 AMD, 0x8086 Intel), else from the name.
function Get-VcVendor([string]$Name, [string]$PciId = '') {
    switch ($PciId.ToLowerInvariant()) { '0x10de' { return 'NVIDIA' } '0x1002' { return 'AMD' } '0x8086' { return 'Intel' } }
    if ($Name -match 'NVIDIA|GeForce|\bRTX\b|\bGTX\b|Quadro') { return 'NVIDIA' }
    if ($Name -match '\bAMD\b|Radeon|\bRX\b') { return 'AMD' }
    if ($Name -match 'Intel|\bArc\b|\bUHD\b|\bIris\b') { return 'Intel' }
    return 'Other'
}
function New-VcCard([int]$Index, [string]$Name, [int64]$Mb, [string]$PciId) {
    [pscustomobject]@{ Index = $Index; Name = $Name; Mb = $Mb; Vendor = (Get-VcVendor $Name $PciId); Rtx = [bool]($Name -match '\bRTX\b') }
}

# Can this card run the game at all? The program refuses a card without hardware MESH SHADERS (SM 6.6) or SV_Barycentrics, because
# the translated pipelines need them and there is no software fallback (host.rs required_shader_caps). That excludes NVIDIA GTX 9xx/10xx,
# AMD RX 400/500 (Polaris), Vega, RX 5000 (RDNA 1) and most Intel integrated graphics (UHD, Iris Xe). This is judged from the card's NAME
# (a guess that spares the user a long cache build on a card that cannot work); the program's own probe at start is the authority.
# Level: Supported | Unsupported | Unknown. Order matters: the first matching rule wins.
function Get-VcSupport($Card) {
    $n = [string]$Card.Name
    $rules = @(
        @('Unsupported', 'GTX\s*(9\d{2}|10\d{2})\b|GTX\s*Titan|TITAN X\b|GT\s*10\d{2}\b|Quadro\s*[MP]\d', 'NVIDIA Maxwell/Pascal (GTX 9xx/10xx) has no mesh shaders'),
        @('Supported', 'GTX\s*16\d{2}|RTX\s*(20|30|40|50)\d{2}|\bRTX\s*[ATL]?\d{3,4}\b|Quadro RTX', 'NVIDIA Turing or newer has mesh shaders'),
        @('Unsupported', '\bRX\s*5\d{3}\b|\bRX\s*5500|Radeon\s*5[0-9]{3}\s*(XT|M)?\b', 'AMD RX 5000 (RDNA 1) has no mesh shaders'),
        @('Unsupported', '\bRX\s*[45]\d{2}\b|\bRX\s*Vega|Radeon\s*VII|Vega\s*\d+|R[79]\s*\d{3}|Radeon\s*HD', 'AMD Polaris/Vega and older have no mesh shaders'),
        @('Supported', '\bRX\s*[679]\d{3}\b|Radeon\s*PRO\s*W[67]\d{3}', 'AMD RDNA 2 or newer has mesh shaders'),
        @('Supported', '\bArc\(TM\)\s*[AB]\d{3}|\bArc\s*[AB]\d{3}', 'Intel Arc discrete cards have mesh shaders (support is early)'),
        @('Unsupported', 'Iris\b.*\bXe\b|Iris\s*Plus|UHD\s*Graphics|HD\s*Graphics', 'Intel integrated graphics (UHD, Iris Xe) has no mesh shaders')
    )
    foreach ($r in $rules) { if ($n -match $r[1]) { return [pscustomobject]@{ Level = $r[0]; Why = $r[2] } } }
    return [pscustomobject]@{ Level = 'Unknown'; Why = 'This card is not in the list of known cards: the program checks it at start.' }
}
# One sentence for the wizard and the console; '' when nothing needs saying.
function Get-VcSupportNote($Card) {
    $s = Get-VcSupport $Card
    switch ($s.Level) {
        'Unsupported' { return "NOT SUPPORTED: $($s.Why). The program will refuse to start on this card (there is no software fallback)." }
        'Unknown' { return $s.Why }
        default { return '' }
    }
}
# What kind of disk a folder lives on: SSD, HDD or Unknown. The game streams a great deal (its own streaming and the shader/texture caches),
# so a hard disk (HDD) means long stalls. Non-admin: Windows' own partition -> disk -> physical disk chain (idea from VIctory-Hydra Auto-Tune).
function Get-VcStorageType([string]$Path) {
    try {
        $full = if (Test-Path $Path) { (Resolve-Path $Path).Path } else { $Path }
        $letter = [IO.Path]::GetPathRoot($full).Substring(0, 1)
        $disk = Get-Partition -DriveLetter $letter -ErrorAction Stop | Get-Disk -ErrorAction Stop | Select-Object -First 1
        $pd = Get-PhysicalDisk -ErrorAction Stop | Where-Object { $_.DeviceId -eq "$($disk.Number)" } | Select-Object -First 1
        if (-not $pd) { return 'Unknown' }
        if ($pd.MediaType -eq 'SSD' -or $pd.BusType -eq 'NVMe') { return 'SSD' }
        if ($pd.MediaType -eq 'HDD') { return 'HDD' }
        return 'Unknown'
    } catch { return 'Unknown' }
}
# One sentence for the wizard: '' unless the disk is a hard disk. $What names what lives there ("the game", "the caches and saves").
function Get-VcStorageNote([string]$Type, [string]$What) {
    if ($Type -eq 'HDD') { return "WARNING: $What is on a hard disk (HDD). The game streams a lot: expect long stalls and slow cache builds. Move it to an SSD." }
    return ''
}
# Free space (GB) on the drive of a folder, and a sentence when it is too little for the caches (about 6-7 GB per graphics card, and the
# shader cache grows while playing: foxhound asks for about 10 GB free). -1: not known.
function Get-VcFreeSpaceGb([string]$Path) {
    try {
        $full = if (Test-Path $Path) { (Resolve-Path $Path).Path } else { $Path }
        $drive = New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($full))
        if (-not $drive.IsReady) { return -1 }
        return [math]::Round($drive.AvailableFreeSpace / 1GB, 1)
    } catch { return -1 }
}
function Get-VcFreeSpaceNote([double]$FreeGb, [string]$What) {
    if ($FreeGb -ge 0 -and $FreeGb -lt 15) { return "WARNING: only $FreeGb GB free where $What live. The pipeline caches take 6-7 GB per graphics card and grow while you play: free at least 15 GB." }
    return ''
}
# The CPU tier by logical threads (tiers from VIctory-Hydra Auto-Tune). Returns Name, Cores, Threads, Tier and a Note ('' when fine).
function Get-VcCpuTier([int]$Threads) {
    if ($Threads -le 0) { return 'unknown' }
    if ($Threads -le 8) { return 'low (8 threads or fewer)' }
    if ($Threads -le 14) { return 'mid (6 cores class)' }
    if ($Threads -le 20) { return 'high (8 cores class)' }
    return 'very high (12 cores or more)'
}
function Get-VcCpu {
    $p = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
    $threads = if ($p) { [int]$p.NumberOfLogicalProcessors } else { 0 }
    $note = ''
    if ($threads -gt 0 -and $threads -lt 8) { $note = "WARNING: only $threads CPU threads. Shader compile and streaming will be slow; the first cache build can take much longer than 30 minutes." }
    [pscustomobject]@{ Name = $(if ($p) { ($p.Name -replace '\s+', ' ').Trim() } else { 'unknown' }); Cores = $(if ($p) { [int]$p.NumberOfCores } else { 0 }); Threads = $threads; Tier = (Get-VcCpuTier $threads); Note = $note }
}
# What the program upscales with on this card, by the same rule start-game.ps1 applies (upscaler = auto): DLSS on RTX cards, FSR on
# every other card. Returns the vendor files that must be in bin\ : @('dlss'), @('fsr'), or both for a mixed PC. No cards known: both.
function Get-VcRequiredUpscalers($Cards) {
    $need = @()
    if (-not $Cards) { return @('dlss', 'fsr') }
    if ($Cards | Where-Object { $_.Rtx }) { $need += 'dlss' }
    if ($Cards | Where-Object { -not $_.Rtx }) { $need += 'fsr' }
    return $need
}
# One plain sentence about a card for the wizard.
function Get-VcVendorNote($Card) {
    switch ($Card.Vendor) {
        'NVIDIA' { if ($Card.Rtx) { return 'NVIDIA RTX: DLSS upscaling (needs the DLSS DLLs in bin\dlss).' } else { return 'NVIDIA without RTX: FSR upscaling (needs the FidelityFX DLLs in bin\fsr); no DLSS, no ray-tracing hardware.' } }
        'AMD' { return 'AMD: FSR upscaling (needs the FidelityFX DLLs in bin\fsr). Keep the Radeon driver current.' }
        'Intel' { return 'Intel: FSR upscaling (needs the FidelityFX DLLs in bin\fsr). Intel Arc support is early; a shared-memory iGPU is too small for the game.' }
        default { return 'Unknown vendor: untested; FSR upscaling is used.' }
    }
}
# The cards, in the order the program counts them (-AdapterIndex). Windows can list one card twice (virtual display adapters),
# so a name with the same memory is listed once. $Exe = bin\vicecity.exe. Without it, Windows' own list is used (Index = -1).
function Get-VcCards([string]$Exe) {
    $cards = @()
    if ($Exe -and (Test-Path $Exe)) {
        foreach ($line in (& $Exe adapters 2>$null)) {
            $f = $line -split "`t"
            if ($f.Count -lt 4) { continue }
            if ($cards | Where-Object { $_.Name -eq $f[1] -and $_.Mb -eq [int64]$f[3] }) { continue }
            $cards += New-VcCard ([int]$f[0]) $f[1] ([int64]$f[3]) $f[2]
        }
    }
    if (-not $cards) {
        foreach ($g in Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue) {
            if ($g.Name -match 'Microsoft Basic|Remote|Virtual') { continue }
            $mb = if ($g.AdapterRAM -gt 0) { [int64]($g.AdapterRAM / 1MB) } else { 0 }
            $cards += New-VcCard -1 $g.Name $mb ''
        }
    }
    return $cards
}

# Win32_VideoController reports at most 4 GB for AdapterRAM; the program's own list (above) is exact.
function Get-VcSuggestedPreset($Card) { if ($Card.Mb -lt 5000) { 'Low' } elseif ($Card.Mb -lt 10000) { 'Medium' } else { 'High' } }
function Get-VcSuggestedMode($Cards) {
    $best = $Cards | Sort-Object Mb -Descending | Select-Object -First 1
    if ($best -and $best.Mb -ge 10000) { 'X' } else { 'S' }
}

function Get-VcProfiles([string]$Store) {
    if (-not (Test-Path $Store)) { return @{ last = ''; profiles = @() } }
    try {
        $j = Get-Content $Store -Raw | ConvertFrom-Json
        return @{ last = [string]$j.last; profiles = @($j.profiles) }
    } catch { Write-Host "profiles.json unreadable, starting a new list ($_)"; return @{ last = ''; profiles = @() } }
}
function Save-VcProfiles([string]$Store, $Db) {
    New-Item -ItemType Directory -Force -Path (Split-Path $Store -Parent) | Out-Null
    ([pscustomobject]@{ last = $Db.last; profiles = @($Db.profiles) }) | ConvertTo-Json -Depth 4 | Set-Content $Store -Encoding UTF8
}
# Adds or replaces (same name) a profile and makes it the last used. Returns the profile.
function Add-VcProfile([string]$Store, [string]$Name, [string]$Mode, [string]$Preset, $Card) {
    if ($Mode -notin 'S', 'X') { throw "not a mode: $Mode" }
    if ($Preset -notin 'Low', 'Medium', 'High') { throw "not a preset: $Preset" }
    $db = Get-VcProfiles $Store
    if (-not $Name.Trim()) { $Name = "Series $Mode $Preset - $($Card.Name)" }
    $p = [pscustomobject]@{ name = $Name.Trim(); mode = $Mode; preset = $Preset; card = $Card.Name; cardMb = $Card.Mb }
    $db.profiles = @($db.profiles | Where-Object { $_.name -ne $p.name }) + $p
    $db.last = $p.name
    Save-VcProfiles $Store $db
    return $p
}

# ---- Profile Editor (launcher window): edit, delete, import and export profiles. Same file as above (Data\profiles.json).
# Changes a profile: finds it by $OldName (rename allowed, a name already used by ANOTHER profile is refused). Returns the profile.
function Set-VcProfile([string]$Store, [string]$OldName, [string]$Name, [string]$Mode, [string]$Preset, $Card) {
    if ($Mode -notin 'S', 'X') { throw "not a mode: $Mode" }
    if ($Preset -notin 'Low', 'Medium', 'High') { throw "not a preset: $Preset" }
    $db = Get-VcProfiles $Store
    if (-not @($db.profiles | Where-Object { $_.name -eq $OldName }).Count) { throw "no profile named '$OldName'" }
    $Name = $Name.Trim(); if (-not $Name) { $Name = $OldName }
    if ($Name -ne $OldName -and @($db.profiles | Where-Object { $_.name -eq $Name }).Count) { throw "there is already a profile named '$Name'" }
    $p = [pscustomobject]@{ name = $Name; mode = $Mode; preset = $Preset; card = $Card.Name; cardMb = $Card.Mb }
    $db.profiles = @($db.profiles | ForEach-Object { if ($_.name -eq $OldName) { $p } else { $_ } })
    if ($db.last -eq $OldName) { $db.last = $Name }
    Save-VcProfiles $Store $db
    return $p
}
function Remove-VcProfile([string]$Store, [string]$Name) {
    $db = Get-VcProfiles $Store
    $db.profiles = @($db.profiles | Where-Object { $_.name -ne $Name })
    if ($db.last -eq $Name) { $db.last = $(if ($db.profiles.Count) { [string]$db.profiles[0].name } else { '' }) }
    Save-VcProfiles $Store $db
}
# Writes the profiles to a file anyone can import again (same format as profiles.json). Returns the count.
function Export-VcProfiles([string]$Store, [string]$File) {
    $db = Get-VcProfiles $Store
    ([pscustomobject]@{ last = $db.last; profiles = @($db.profiles) }) | ConvertTo-Json -Depth 4 | Set-Content $File -Encoding UTF8
    return @($db.profiles).Count
}
# Reads profiles from a file (a profiles.json, or one profile) and adds them. A bad entry is skipped and reported, a name already used
# gets " (imported)" added. Returns @{ Added = n; Skipped = @(reasons) }. Never changes an existing profile.
function Import-VcProfiles([string]$Store, [string]$File) {
    $added = 0; $skipped = @()
    if (-not (Test-Path -LiteralPath $File)) { return @{ Added = 0; Skipped = @("no such file: $File") } }
    try { $j = Get-Content -LiteralPath $File -Raw | ConvertFrom-Json } catch { return @{ Added = 0; Skipped = @("not a JSON file: $File") } }
    $list = if ($j.profiles) { @($j.profiles) } elseif ($j.name) { @($j) } else { @() }
    if (-not $list.Count) { return @{ Added = 0; Skipped = @('the file holds no profiles') } }
    $db = Get-VcProfiles $Store
    foreach ($p in $list) {
        $n = ([string]$p.name).Trim()
        if (-not $n) { $skipped += 'a profile without a name'; continue }
        if ([string]$p.mode -notin 'S', 'X') { $skipped += "'$n': mode must be S or X"; continue }
        $pre = if ([string]$p.preset) { [string]$p.preset } else { 'Medium' }
        if ($pre -notin 'Low', 'Medium', 'High') { $skipped += "'$n': preset must be Low, Medium or High"; continue }
        $name = $n; $k = 1
        while (@($db.profiles | Where-Object { $_.name -eq $name }).Count) { $k++; $name = if ($k -eq 2) { "$n (imported)" } else { "$n (imported $($k - 1))" } }
        $db.profiles = @($db.profiles) + [pscustomobject]@{ name = $name; mode = [string]$p.mode; preset = $pre; card = [string]$p.card; cardMb = $(if ($p.cardMb) { [int64]$p.cardMb } else { 0 }) }
        $added++
    }
    if ($added -and -not $db.last) { $db.last = [string]$db.profiles[0].name }
    if ($added) { Save-VcProfiles $Store $db }
    return @{ Added = $added; Skipped = $skipped }
}

# Is this the folder that holds the game? Returns @{ Ok; Message }.
function Test-VcGameFolder([string]$Dir) {
    if (-not $Dir.Trim()) { return @{ Ok = $false; Message = 'No folder chosen yet.' } }
    if (-not (Test-Path $Dir -PathType Container)) { return @{ Ok = $false; Message = 'That folder does not exist.' } }
    if (Test-Path (Join-Path $Dir 'game_scarlett_master.exe')) { return @{ Ok = $true; Message = 'Found game_scarlett_master.exe. This is the game folder.' } }
    # a wrapper folder: the game is one level down (check-game.ps1 also repairs that before every start)
    $inner = Get-ChildItem $Dir -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'game_scarlett_master.exe') } | Select-Object -First 1
    if ($inner) { return @{ Ok = $false; Message = "The game is one folder deeper: choose $($inner.FullName)" } }
    return @{ Ok = $false; Message = 'game_scarlett_master.exe is not in that folder.' }
}

# The report of setup.ps1 -Check as data: each line starting with ok / MISSING / WARNING, and whether it ends READY.
function Get-VcSetupReport([string]$SetupScript) {
    $lines = @(& powershell -NoProfile -ExecutionPolicy Bypass -File $SetupScript -Check 2>&1 | ForEach-Object { "$_" })
    $items = @()
    foreach ($l in $lines) {
        if ($l -match '^\s+(ok|MISSING|WARNING)\s+(.*)$') { $items += [pscustomobject]@{ State = $Matches[1]; What = $Matches[2] } }
    }
    [pscustomobject]@{ Ready = [bool]($lines | Where-Object { $_ -like 'READY*' }); Items = $items; Text = ($lines -join "`r`n") }
}
