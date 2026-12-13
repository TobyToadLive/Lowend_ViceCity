# vc-config.ps1: reads and writes the one settings file of this PC, config\vicecity.ini. Dot-source it:  . "$PSScriptRoot\vc-config.ps1"
#   Get-VcConfig                      all settings as a hashtable (defaults, then what config\vicecity.ini says)
#   Set-VcConfigValue game_dir 'D:\G' change or add one line; other lines and comments stay
#   Read-VcIni <file>                 any key = value file (presets use the same format)
# Keys: game_dir (folder with game_scarlett_master.exe), game_source (a good copy of the game, only read),
#       data_root (where Caches and Data live), and the optional overrides frame_rate and stream_budget (they beat the preset).
$script:VcProgram = Split-Path -Parent $PSScriptRoot                         # ...\Runtime
$script:VcIni = Join-Path $script:VcProgram 'config\vicecity.ini'

function Read-VcIni([string]$Path) {
    $h = [ordered]@{}
    if (-not (Test-Path $Path)) { return $h }
    foreach ($line in Get-Content $Path) {
        $t = ($line -replace '[;#].*$', '').Trim()
        if (-not $t) { continue }
        $k, $v = $t -split '=', 2
        if ($null -eq $v) { throw "${Path}: not a 'key = value' line: $line" }
        $h[$k.Trim().ToLowerInvariant()] = $v.Trim()
    }
    return $h
}

function Get-VcConfig {
    $workspace = Split-Path -Parent $script:VcProgram       # the folder with Game\, AI Files\, Runtime\
    $c = [ordered]@{ game_dir = (Join-Path $workspace 'Game'); game_source = ''; data_root = $script:VcProgram }
    if ($env:AGT6_ROOT) { $c['data_root'] = $env:AGT6_ROOT }
    foreach ($kv in (Read-VcIni $script:VcIni).GetEnumerator()) { $c[$kv.Key] = $kv.Value }
    return $c
}

function Set-VcConfigValue([string]$Key, [string]$Value) {
    New-Item -ItemType Directory -Force -Path (Split-Path $script:VcIni -Parent) | Out-Null
    if (-not (Test-Path $script:VcIni)) {
        @('; ViceCity settings of THIS PC (not in git; launcher\setup.ps1 writes it, you may edit it).',
          '; game_dir      folder that holds game_scarlett_master.exe',
          '; game_source   a good copy of the game; launcher\check-game.ps1 only READS it to restore missing or wrong files',
          '; data_root     where Data\profiles.json (the launcher profiles) lives (default: the program folder; shader caches: Game\Caches, saves: Game\Player Data)',
          '; Optional overrides of the preset (presets\Low|Medium|High.ini): frame_rate = 30|40|60   stream_budget = default|<MB>') |
            Set-Content $script:VcIni -Encoding UTF8
    }
    $lines = @(Get-Content $script:VcIni)
    $done = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match "^\s*$([regex]::Escape($Key))\s*=") { $lines[$i] = "$Key = $Value"; $done = $true }
    }
    if (-not $done) { $lines += "$Key = $Value" }
    $lines | Set-Content $script:VcIni -Encoding UTF8
}

# Memory preflight (idea from darner's low_commit warning): the title asks Windows for tens of GB of commit (one run committed 35 GB),
# and when commit runs out the whole process fails with no card error. Commit limit = RAM + page files. Returns RAM, page file, limit
# in GB and Warn = a sentence when the limit is under 48 GB, else ''. Never blocks anything.
# How big the page file should be so that Windows can promise 64 GB of memory (RAM + page file): the game asks for 20-35 GB
# (one run committed 35 GB) and the programs you keep open add to it; at 48 GB the game was starved in measured runs (12 Dec 2026).
# 0 when the PC already has it. Pure, so tests can feed it any PC.
function Get-VcPageFileNeedGB([double]$RamGB, [double]$PageFileGB) {
    $want = [math]::Max(0, 64 - [math]::Round($RamGB))
    if ($PageFileGB -ge $want) { return 0 }
    return [int]$want
}
function Get-VcMemory {
    $os = Get-CimInstance Win32_OperatingSystem
    $ram = [math]::Round($os.TotalVisibleMemorySize / 1MB)
    $limit = [math]::Round($os.TotalVirtualMemorySize / 1MB)
    $free = [math]::Round($os.FreeVirtualMemory / 1MB, 1)
    $warn = ''
    if ($limit -lt 48) { $warn = "Windows can promise only $limit GB of memory (RAM $ram GB + page file $($limit - $ram) GB). The game can need up to about 48 GB: make the page file larger (System > Advanced > Performance > Virtual memory, 48-64 GB), or the game may crash." }
    $need = Get-VcPageFileNeedGB $ram ($limit - $ram)
    $advice = ''
    if ($need -gt 0) { $advice = "Windows can promise $limit GB of memory (RAM $ram GB + page file $($limit - $ram) GB). The game asks for 20-35 GB and your other programs add to it, so it can run short and slow to a crawl. Make the page file $need GB (the button does it; it needs your OK and a RESTART of the PC before you start the game)." }
    $headWarn = ''
    if ($free -lt 24) { $headWarn = "Only $free GB of memory are free for the game right now (other programs hold $([math]::Round($limit - $free, 1)) GB; the game asks for 20-35 GB). Close big programs (a browser with many tabs, an AI model, a video editor) or the game may slow to a crawl." }
    [pscustomobject]@{ RamGB = $ram; PageFileGB = $limit - $ram; CommitLimitGB = $limit; Warn = $warn; FreeGB = $free; NeedPageFileGB = $need; Advice = $advice; HeadroomWarn = $headWarn }
}

# The GAME's processes: vicecity.exe (and -x, -diag) from a "bin" folder. NOT the launcher: ViceCity.exe in the install folder has the same
# name once case is ignored (PowerShell's Get-Process and Windows do), so a plain Get-Process vicecity finds the launcher itself and the updater
# took it for the running game. A process whose folder can not be read counts as the game (better to ask the user to close it than to overwrite it).
function Get-VcGameProcess([string]$Root = '') {
    Get-Process vicecity, vicecity-x, vicecity-diag -ErrorAction SilentlyContinue | Where-Object {
        $p = $null; try { $p = $_.Path } catch { }
        if (-not $p) { return $true }
        if ((Split-Path -Leaf (Split-Path -Parent $p)) -ine 'bin') { return $false }          # the launcher (ViceCity.exe), not the game
        # -Root: only a game that runs from THIS install (another install's game does not block this install's update)
        if ($Root) { return $p.StartsWith($Root.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) }
        return $true
    }
}
