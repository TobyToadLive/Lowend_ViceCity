# vc-advanced.ps1: the "Advanced settings" of the launcher = the game's own settings file, with real controls instead of text. Dot-source it
# (needs vc-config.ps1 first):
#   Find-VcSettingsFiles                 the settings files of this PC: Game\Player Data\<card>\<title id>\settings.ini (the game writes one per card)
#   Read-VcSettingsFile <path>           every option: Section, Key, Value, Title, Text, Values (the allowed ones), When (when it takes effect)
#   Set-VcSettingsValue <path> <key> <value>   change ONE line; every comment, blank line and the inline comment of that line stay
# The file explains itself: above each option are comment lines "; Title. What it does ..." and "; Values: a, b, c. Takes effect ...".
# That text is what the launcher shows. Nothing here knows the options by name, so a new option of the game shows up by itself.
# The in-game ~ screen keeps only frame generation and upscaling (live) and the controls; everything else is changed here.

function Find-VcSettingsFiles {
    $data = Join-Path ([string](Get-VcConfig)['game_dir']) 'Player Data'
    if (-not (Test-Path $data)) { return @() }
    $out = @()
    foreach ($cardDir in Get-ChildItem $data -Directory -ErrorAction SilentlyContinue) {
        foreach ($titleDir in Get-ChildItem $cardDir.FullName -Directory -ErrorAction SilentlyContinue) {
            $p = Join-Path $titleDir.FullName 'settings.ini'
            if (Test-Path $p) { $out += [pscustomobject]@{ Card = $cardDir.Name; Path = $p } }
        }
    }
    return $out
}

# Splits "Title. rest of the sentence" at the first full stop that is followed by a space (the title has none inside).
function Split-VcSettingTitle([string]$Line) {
    $m = [regex]::Match($Line, '^(.+?)\.\s+(.*)$')
    if ($m.Success) { return @($m.Groups[1].Value, $m.Groups[2].Value) }
    return @($Line.TrimEnd('.'), '')
}

function Read-VcSettingsFile([string]$Path) {
    $entries = @()
    $section = ''; $block = @()
    foreach ($raw in [IO.File]::ReadAllLines($Path)) {
        $line = $raw.TrimStart([char]0xFEFF)
        if ($line -match '^\s*\[([^\]]+)\]') { $section = $Matches[1]; $block = @(); continue }
        if ($line -match '^\s*[;#]') { $block += ($line -replace '^\s*[;#]\s?', ''); continue }
        if (-not $line.Trim()) { $block = @(); continue }
        $kv = $line -split '=', 2
        if ($kv.Count -ne 2) { $block = @(); continue }
        $key = $kv[0].Trim()
        $value = ($kv[1] -split '[;#]', 2)[0].Trim()
        $title = $key; $text = ''; $values = @(); $when = ''
        if ($block.Count) {
            $t = Split-VcSettingTitle $block[0]; $title = $t[0]; $text = $t[1]
            foreach ($b in ($block | Select-Object -Skip 1)) {
                if ($b -match '^Values:\s*(.*)$') {
                    $rest = $Matches[1]
                    $cut = [regex]::Match($rest, '\.\s+(Takes effect|Needs|Works|Read|An environment|LARP_|VICECITY_)')
                    $list = if ($cut.Success) { $rest.Substring(0, $cut.Index) ; $when = $rest.Substring($cut.Index + 1).Trim() } else { $rest.TrimEnd('.') }
                    $values = @(($list -split ',\s*') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
                } else { $text += ' ' + $b }
            }
        }
        $entries += [pscustomobject]@{ Section = $section; Key = $key; Value = $value; Title = $title; Text = $text.Trim(); Values = $values; When = $when }
        $block = @()
    }
    return $entries
}

# Changes the value of ONE key (the first line "key = ...", case-insensitive), keeping the whitespace before the value and the inline
# comment. Throws when the key is not in the file or the value would break the line. Returns $true.
function Set-VcSettingsValue([string]$Path, [string]$Key, [string]$Value) {
    if ($Value -match '[\r\n]') { throw 'a value can not hold a line break' }
    if (Get-Command Backup-VcSettings -ErrorAction SilentlyContinue) { [void](Backup-VcSettings $Path) }      # one backup (settings.ini.launcher.bak) before the launcher first changes a file
    $enc = New-Object Text.UTF8Encoding($false)
    $bytes = [IO.File]::ReadAllBytes($Path); $bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $text = $enc.GetString($bytes); if ($bom) { $text = $text.Substring(1) }
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = $text -split "`r?`n"
    $hit = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match "^\s*$([regex]::Escape($Key))\s*=") { $hit = $i; break } }
    if ($hit -lt 0) { throw "no option '$Key' in $Path" }
    $m = [regex]::Match($lines[$hit], '^(?<head>\s*[^=]+=\s*)(?<val>[^;#]*?)(?<tail>\s*[;#].*)?$')
    $lines[$hit] = $m.Groups['head'].Value + $Value + $(if ($m.Groups['tail'].Success) { ' ' + $m.Groups['tail'].Value.TrimStart() } else { '' })
    $tmp = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, ($lines -join $nl), (New-Object Text.UTF8Encoding($bom)))
    Move-Item -LiteralPath $tmp -Destination $Path -Force
    return $true
}
