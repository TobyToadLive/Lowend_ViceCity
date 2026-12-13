# vc-detail.ps1: the title's own detail settings, lowered or put back, through the runtime's settings.ini (one per card, in
# Data\<card>\...). Dot-source it:  . "$PSScriptRoot\vc-detail.ps1"
# A DETAIL SET is a list of settings.ini keys and the lower value each takes:
#   SmallCard  what -LowAssets asks of a 4 GB class card: less is streamed (textures, object/grass distance, HD vehicles)
#   Potato     fewer and cheaper draws, for frame rate alone (-Detail Potato, or `detail = potato` in a preset). Ported from the
#              JustCity "Potato" detail level (2026-12-07; GPL-3.0, itself from VIctory-Hydra's strongest preset): detailed models
#              come in nearer (object distance), small objects are culled sooner, the lowest vehicle models, the lowest shadow and
#              fog quality. JustCity writes these into the title's memory; here they are the same settings the title reads from
#              its own settings file, set with the settings.ini keys this runtime exposes, each at the nearest value the file
#              allows (object distance 0.2 -> 0.25, small-cull 3.5 -> 4, vehicle bias 1.5 -> 1). Not measured on our cards yet:
#              on the GTX 1650 the frame is pixel-bound, so this may gain nothing there (it helps CPU/draw-bound PCs): the test decides.
# Only keys still at `default` are changed, so a value the player set by hand is left alone; a key is put back to `default` only if it
# holds the value of a set that is not asked for now.

function Get-VcDetailSet([string]$Name) {
    switch ($Name) {
        'SmallCard' { return [ordered]@{
                texture_distance_all = '0.25'; object_detail_distance = '0.5'; grass_lod = '0.25'
                decoration_texture_shift = '2'; people_texture_limit = 'low'; people_props_texture_limit = 'low'
                vehicle_texture_limit = 'low'; weapon_texture_limit = 'low'; texture_streaming_quality = 'low'
                texture_quality = 'low'; vehicle_hd_count = '1'; hair_gpu_memory_budget = 'low' } }
        'Potato' { return [ordered]@{
                object_detail_distance = '0.25'; small_cull_threshold = '4'; vehicle_lod_bias = '1'; grass_lod = '0.25'
                local_shadow_quality = 'low'; directional_shadow_quality = 'low'; volumetrics_quality = 'low'; vehicle_hd_count = '1' } }
        default { throw "no detail set named '$Name' (SmallCard or Potato)" }
    }
}
# Potato first: where both are asked for, a key takes the more aggressive value (the first set to change a key keeps it).
$script:VcDetailNames = 'Potato', 'SmallCard'

# The values a key allows, from the "; Values: a, b, c." comment above it in settings.ini ($null: not listed).
function Get-VcAllowedValues([string[]]$IniLines, [string]$Key) {
    for ($n = 0; $n -lt $IniLines.Count; $n++) {
        if ($IniLines[$n] -match "^$([regex]::Escape($Key)) = ") {
            for ($k = $n - 1; $k -ge 0 -and $IniLines[$k].StartsWith(';'); $k--) {
                if ($IniLines[$k] -match '^; Values: (.+?)\.( |$)') { return @($Matches[1] -split ',\s*' | ForEach-Object { $_.Trim() }) }
            }
            return $null
        }
    }
    return $null
}
# Problems of a set against a settings.ini: a key that is not in the file, or a value the file does not allow. Empty = fine.
function Test-VcDetailSet($Set, [string[]]$IniLines) {
    $problems = @()
    foreach ($key in $Set.Keys) {
        if (-not ($IniLines | Where-Object { $_ -match "^$([regex]::Escape($key)) = " })) { $problems += "$key is not in settings.ini"; continue }
        $allowed = Get-VcAllowedValues $IniLines $key
        if ($allowed -and $allowed -notcontains $Set[$key]) { $problems += "$key = $($Set[$key]) is not allowed (allowed: $($allowed -join ', '))" }
    }
    return $problems
}
# The lines of a settings.ini after `Active` sets are applied and every other set is put back. Returns the new lines.
function Get-VcDetailLines([string[]]$IniLines, [string[]]$Active) {
    $new = $IniLines
    foreach ($name in $script:VcDetailNames) {
        $set = Get-VcDetailSet $name
        $on = $Active -contains $name
        foreach ($key in $set.Keys) {
            if ($on) { $from, $to = 'default', $set[$key] }
            else {
                # put back only if no ACTIVE set wants this key at another value
                $wanted = $Active | Where-Object { (Get-VcDetailSet $_).Contains($key) }
                if ($wanted) { continue }
                $from, $to = $set[$key], 'default'
            }
            $new = $new -replace "^$([regex]::Escape($key)) = $([regex]::Escape($from))$", "$key = $to"
        }
    }
    return $new
}
# Applies it to every settings.ini under $DataDir (only writes a file that changes). Returns how many files changed.
function Set-VcDetail([string]$DataDir, [string[]]$Active) {
    $changed = 0
    Get-ChildItem $DataDir -Filter settings.ini -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
        $text = Get-Content $_.FullName
        $new = Get-VcDetailLines $text $Active
        if (($new -join "`n") -ne ($text -join "`n")) { Set-Content $_.FullName $new; $changed++ }
    }
    return $changed
}
