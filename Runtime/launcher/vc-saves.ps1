# vc-saves.ps1: bring an existing save into ViceCity, with checks first. Dot-source it:  . "$PSScriptRoot\vc-saves.ps1"
#   Find-VcSaves <folder>                 look for saves under a folder the user picked; returns every saves root found (best first)
#   Test-VcSaves <saves root>             check them exactly like the game's own save code (runtime: crates/vicecity-hle .../xgamesave.rs)
#   Get-VcSaveConflicts <check> <dest>    which containers already exist at the destination
#   Import-VcSaves <check> <dest> ...     back up what is there, copy, verify every file by hash; never touches the source
#   Remove-VcImportedOriginals <result>   delete the source containers that were copied AND verified (the caller asks the user first)
#   Get-VcCardFolderName <name> <vendor>  the per-card folder name start-game.ps1 uses ("Nvidia 3050")
# A save here is the game's own layout:  saves\<user id 16 hex>\<service config id>\<container name>~<hash>\v<N>\{manifest,0,1,...}
# The user id is fixed by the runtime (0009000000000001), the service config id of this title ends in its title id (7952987A).
# Nothing here reads game files; it only reads the folder the user chose and writes under Game\Player Data\<card>\<title id>\saves.

if (-not ('VcFnv' -as [type])) {
    Add-Type -TypeDefinition @'
public static class VcFnv {
    // 64-bit FNV-1a of the exact container name, as the runtime names a container's folder (stable across builds).
    public static ulong Hash(byte[] data) { unchecked { ulong h = 0xcbf29ce484222325UL; foreach (byte b in data) { h ^= b; h *= 0x100000001b3UL; } return h; } }
}
'@
}
$script:VcSaveXuid = '0009000000000001'
$script:VcTitleId = '7952987A'
$script:VcSaveQuota = 256MB

# the name made safe for a file name: letters, digits, - and _ stay, every other byte becomes %XX
function Get-VcSaveFileName([string]$Name) {
    $sb = New-Object Text.StringBuilder
    foreach ($b in [Text.Encoding]::UTF8.GetBytes($Name)) {
        if (($b -ge 65 -and $b -le 90) -or ($b -ge 97 -and $b -le 122) -or ($b -ge 48 -and $b -le 57) -or $b -eq 45 -or $b -eq 95) { [void]$sb.Append([char]$b) } else { [void]$sb.Append('%' + $b.ToString('X2')) }
    }
    return $sb.ToString()
}
# the container's folder: its name made safe (at most 100 characters) + ~ + the hash of the exact name
function Get-VcSaveContainerFolder([string]$Name) {
    $hash = [VcFnv]::Hash([Text.Encoding]::UTF8.GetBytes($Name))
    $readable = Get-VcSaveFileName $Name; if ($readable.Length -gt 100) { $readable = $readable.Substring(0, 100) }
    return ('{0}~{1:x16}' -f $readable, $hash)
}
# the documented container-name rule (path part: letters, digits, _ and /; file part: letters, digits, _ . -; not empty, no .., not ending in .; 256 at most)
function Test-VcSaveContainerName([string]$Name) {
    if ($Name.Length -eq 0 -or $Name.Length -gt 256) { return $false }
    $slash = $Name.LastIndexOf('/'); $path = if ($slash -ge 0) { $Name.Substring(0, $slash) } else { '' }; $file = if ($slash -ge 0) { $Name.Substring($slash + 1) } else { $Name }
    return (($path -match '^[A-Za-z0-9_/]*$') -and $file.Length -gt 0 -and -not $file.EndsWith('.') -and -not $file.Contains('..') -and ($file -match '^[A-Za-z0-9_.\-]+$'))
}
# manifest = length-prefixed strings (u32 little-endian): container name, display name, then every blob name. $null = unreadable.
function ConvertFrom-VcSaveManifest([byte[]]$Bytes) {
    $out = New-Object Collections.Generic.List[string]; $pos = 0
    while ($pos -lt $Bytes.Length) {
        if ($pos + 4 -gt $Bytes.Length) { return $null }
        $len = [BitConverter]::ToUInt32($Bytes, $pos); $pos += 4
        if ($len -gt ($Bytes.Length - $pos)) { return $null }
        try { $out.Add((New-Object Text.UTF8Encoding($false, $true)).GetString($Bytes, $pos, [int]$len)) } catch { return $null }
        $pos += [int]$len
    }
    if ($out.Count -lt 2) { return $null }
    return , @($out)
}
function Get-VcSaveVersionNumber([string]$Name) { if ($Name -match '^v([1-9][0-9]*)$') { return [uint64]$Matches[1] } return $null }

# the container at <dir> (the folder with the vN folders): its newest COMPLETE version, like the game's `current()`
function Get-VcSaveContainer([string]$Dir) {
    $r = [ordered]@{ Dir = $Dir; Folder = (Split-Path $Dir -Leaf); Name = ''; Display = ''; Version = 0; VersionDir = ''; Blobs = 0; Bytes = [int64]0; Problems = @(); Warnings = @() }
    $versions = @(); $highest = [uint64]0
    foreach ($e in Get-ChildItem -LiteralPath $Dir -Force -ErrorAction SilentlyContinue) {
        $n = Get-VcSaveVersionNumber $e.Name
        if ($null -ne $n) { if ($n -gt $highest) { $highest = $n }; if ($e.PSIsContainer) { $versions += [uint64]$n } }
        elseif ($e.Name -match '^v[1-9][0-9]*\.new$') { $r.Warnings += "leftover half-written version '$($e.Name)' is not imported" }
    }
    if (-not $versions.Count) { $r.Problems += 'no version folder (v1, v2, ...)'; return [pscustomobject]$r }
    $skippedNewer = @()
    foreach ($n in ($versions | Sort-Object -Descending)) {
        $vd = Join-Path $Dir "v$n"; $mf = Join-Path $vd 'manifest'
        if (-not (Test-Path -LiteralPath $mf -PathType Leaf)) { $skippedNewer += "v$n has no manifest"; continue }
        $names = ConvertFrom-VcSaveManifest ([IO.File]::ReadAllBytes($mf))
        if (-not $names) { $skippedNewer += "v$n manifest is unreadable"; continue }
        $cname = $names[0]; $display = $names[1]; $blobs = @(); if ($names.Count -gt 2) { $blobs = @($names[2..($names.Count - 1)]) }
        if ((Get-VcSaveContainerFolder $cname) -ne $r.Folder -and (Get-VcSaveContainerFolder $cname).ToLowerInvariant() -ne $r.Folder.ToLowerInvariant()) { $skippedNewer += "v$n names '$cname' but sits in the folder '$($r.Folder)'"; continue }
        $bytes = [int64]0; $complete = $true; $zero = 0
        for ($i = 0; $i -lt $blobs.Count; $i++) {
            $bf = Join-Path $vd "$i"
            if (-not (Test-Path -LiteralPath $bf -PathType Leaf)) { $complete = $false; break }
            $len = (Get-Item -LiteralPath $bf).Length; $bytes += $len; if ($len -eq 0) { $zero++ }
        }
        if (-not $complete) { $skippedNewer += "v$n is missing part $i of $($blobs.Count)"; continue }
        $r.Name = $cname; $r.Display = $display; $r.Version = $n; $r.VersionDir = $vd; $r.Blobs = $blobs.Count; $r.Bytes = $bytes
        if ($skippedNewer.Count) { $r.Warnings += ('a newer version is damaged (' + ($skippedNewer -join '; ') + '): the game would use v' + $n + ', and so does the import') }
        if ($zero) { $r.Warnings += "$zero empty part(s)" }
        if (-not (Test-VcSaveContainerName $cname)) { $r.Warnings += "the container name '$cname' breaks the documented naming rule" }
        return [pscustomobject]$r
    }
    $r.Problems += ('no complete version (' + ($skippedNewer -join '; ') + ')')
    return [pscustomobject]$r
}

# every saves root under (or at, or around) a folder the user picked. A container is found by its  <container>\v<N>\manifest  file.
function Find-VcSaves([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Container)) { return @() }
    $full = (Resolve-Path -LiteralPath $Path).Path.TrimEnd('\')
    $found = @{}
    foreach ($m in @(Get-ChildItem -LiteralPath $full -Recurse -Depth 9 -Filter manifest -File -Force -ErrorAction SilentlyContinue)) {
        $vd = $m.Directory; if ($null -eq (Get-VcSaveVersionNumber $vd.Name)) { continue }
        $cont = $vd.Parent; if (-not $cont) { continue }; $cfg = $cont.Parent; if (-not $cfg) { continue }; $usr = $cfg.Parent; if (-not $usr) { continue }; $root = $usr.Parent; if (-not $root) { continue }
        if ($usr.Name -notmatch '^[0-9A-Fa-f]{16}$') { continue }
        $k = $root.FullName; if (-not $found.ContainsKey($k)) { $found[$k] = @{} }; $found[$k][$cont.FullName] = $true
    }
    # the user picked a container or a folder inside one: look upward
    if (-not $found.Count) {
        $cur = Get-Item -LiteralPath $full
        for ($up = 0; $up -lt 5 -and $cur; $up++) {
            if ($cur.Name -match '^[0-9A-Fa-f]{16}$' -and $cur.Parent) { return @(Find-VcSaves $cur.Parent.FullName) }
            if ($cur.Name -match '~[0-9a-f]{16}$' -and $cur.Parent -and $cur.Parent.Parent -and $cur.Parent.Parent.Parent) { return @(Find-VcSaves $cur.Parent.Parent.Parent.FullName) }
            $cur = $cur.Parent
        }
    }
    return @($found.Keys | Sort-Object { - $found[$_].Count } | ForEach-Object { [pscustomobject]@{ Root = $_; Containers = $found[$_].Count } })
}

# The checks. Ok = nothing that would make the game refuse or misread them. Problems stop the import; Warnings are told to the user.
function Test-VcSaves([string]$Root) {
    $res = [ordered]@{ Root = $Root; Ok = $false; Containers = @(); Problems = @(); Warnings = @(); Bytes = [int64]0; Files = 0 }
    if (-not (Test-Path -LiteralPath $Root -PathType Container)) { $res.Problems += "the folder '$Root' does not exist"; return [pscustomobject]$res }
    $items = @()
    foreach ($usr in @(Get-ChildItem -LiteralPath $Root -Directory -Force -ErrorAction SilentlyContinue)) {
        if ($usr.Name -notmatch '^[0-9A-Fa-f]{16}$') { $res.Warnings += "'$($usr.Name)' is not a user folder and is ignored"; continue }
        if ($usr.Name.ToUpperInvariant() -ne $script:VcSaveXuid) { $res.Warnings += "the user folder is $($usr.Name): the game has one user ($($script:VcSaveXuid)), the saves are stored under that" }
        foreach ($cfg in @(Get-ChildItem -LiteralPath $usr.FullName -Directory -Force -ErrorAction SilentlyContinue)) {
            if ($cfg.Name -notmatch ([regex]::Escape($script:VcTitleId) + '$') -and $cfg.Name -ne 'default') {
                $res.Problems += "these saves belong to another game or service (configuration '$($cfg.Name)', this game ends in $($script:VcTitleId))"; continue
            }
            foreach ($cd in @(Get-ChildItem -LiteralPath $cfg.FullName -Directory -Force -ErrorAction SilentlyContinue)) {
                $c = Get-VcSaveContainer $cd.FullName
                $c | Add-Member -NotePropertyName User -NotePropertyValue $usr.Name -Force; $c | Add-Member -NotePropertyName Config -NotePropertyValue $cfg.Name -Force
                $items += $c
            }
        }
    }
    foreach ($c in $items) {
        foreach ($p in $c.Problems) { $res.Problems += "save '$($c.Folder)': $p" }
        foreach ($w in $c.Warnings) { $res.Warnings += "save '$(if ($c.Name) { $c.Name } else { $c.Folder })': $w" }
        if (-not $c.Problems.Count) { $res.Containers += $c; $res.Bytes += $c.Bytes; $res.Files += ($c.Blobs + 1) }
    }
    if (-not $res.Containers.Count -and -not $res.Problems.Count) { $res.Problems += 'no saves found in this folder' }
    if ($res.Bytes -gt $script:VcSaveQuota) { $res.Problems += ('the saves are ' + [int]($res.Bytes / 1MB) + ' MB; the game allows 256 MB per user') }
    $res.Ok = ($res.Containers.Count -gt 0 -and -not $res.Problems.Count)
    return [pscustomobject]$res
}

# where a container lands:  <dest saves>\<user id>\<config id>\<container folder>
function Get-VcSaveTarget($Container, [string]$DestSaves) { return (Join-Path (Join-Path (Join-Path $DestSaves $script:VcSaveXuid) $Container.Config) $Container.Folder) }
function Get-VcSaveConflicts($Check, [string]$DestSaves) { return @($Check.Containers | Where-Object { Test-Path -LiteralPath (Get-VcSaveTarget $_ $DestSaves) }) }

# Windows (a virus scanner, the indexer) can hold a folder for a moment after it is deleted or renamed: delete and rename wait and retry.
function Remove-VcTree([string]$Path) {
    for ($i = 0; $i -lt 40 -and (Test-Path -LiteralPath $Path); $i++) { try { Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop } catch { Start-Sleep -Milliseconds 100 } }
    if (Test-Path -LiteralPath $Path) { throw "could not remove $Path" }
}
function Rename-VcFolder([string]$Path, [string]$NewName) {
    $target = Join-Path (Split-Path $Path -Parent) $NewName
    for ($i = 0; $i -lt 40; $i++) { try { Rename-Item -LiteralPath $Path -NewName $NewName -ErrorAction Stop; break } catch { Start-Sleep -Milliseconds 100 } }
    for ($i = 0; $i -lt 40 -and -not (Test-Path -LiteralPath $target); $i++) { Start-Sleep -Milliseconds 100 }
    if (-not (Test-Path -LiteralPath $target)) { throw "could not rename $Path" }
}

# Copies the checked containers (only their newest complete version) into <dest saves>, after a backup of what is there, and verifies
# every copied file by hash. -Overwrite names the existing containers that may be replaced (by container name); the others are kept.
function Import-VcSaves($Check, [string]$DestSaves, [string[]]$Overwrite = @(), [string]$BackupRoot = '') {
    $r = [ordered]@{ Ok = $false; Imported = @(); Kept = @(); Failed = @(); Backup = ''; Verified = 0; Message = '' }
    if (-not $Check -or -not $Check.Ok) { $r.Message = 'the saves did not pass the check'; return [pscustomobject]$r }
    $srcFull = [IO.Path]::GetFullPath($Check.Root).TrimEnd('\'); $dstFull = [IO.Path]::GetFullPath($DestSaves).TrimEnd('\')
    if ($srcFull -ieq $dstFull -or $srcFull.StartsWith($dstFull + '\', [StringComparison]::OrdinalIgnoreCase) -or $dstFull.StartsWith($srcFull + '\', [StringComparison]::OrdinalIgnoreCase)) {
        $r.Message = 'these are the saves the game already uses (or they overlap them): nothing was imported, nothing was changed'; return [pscustomobject]$r          # importing onto itself would delete the data it copies from
    }
    try {
        New-Item -ItemType Directory -Force $DestSaves | Out-Null
        if (@(Get-ChildItem -LiteralPath $DestSaves -Recurse -File -Force -ErrorAction SilentlyContinue).Count) {          # something is there: keep a full copy first
            $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'; $bkBase = Join-Path $(if ($BackupRoot) { $BackupRoot } else { Split-Path $DestSaves -Parent }) "saves-before-import-$stamp"; $bk = $bkBase; $k = 1; while (Test-Path -LiteralPath $bk) { $k++; $bk = "$bkBase-$k" }          # never reuse or merge into an older backup
            New-Item -ItemType Directory -Force $bk | Out-Null
            Copy-Item -LiteralPath (Join-Path $DestSaves '*') -Destination $bk -Recurse -Force
            $r.Backup = $bk
        }
        foreach ($c in $Check.Containers) {
            $dst = Get-VcSaveTarget $c $DestSaves
            if (Test-Path -LiteralPath $dst) {
                if ($Overwrite -notcontains $c.Name) { $r.Kept += $c.Name; continue }
                Remove-VcTree $dst          # waits until Windows has really finished deleting it, so the new copy is never made inside a folder that is still going away
            }
            $stage = Join-Path $dst "v$($c.Version).new"; New-Item -ItemType Directory -Force $stage | Out-Null          # all or nothing, like the game: write v<N>.new, then one rename
            Copy-Item -Path (Join-Path $c.VersionDir '*') -Destination $stage -Recurse -Force
            Rename-VcFolder $stage "v$($c.Version)"
            $ok = $true; $n = 0
            foreach ($f in Get-ChildItem -LiteralPath $c.VersionDir -Recurse -File -Force) {
                $rel = $f.FullName.Substring($c.VersionDir.Length).TrimStart('\'); $copy = Join-Path (Join-Path $dst "v$($c.Version)") $rel
                if (-not (Test-Path -LiteralPath $copy) -or (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $copy -Algorithm SHA256).Hash) { $ok = $false; break }
                $n++
            }
            $back = Get-VcSaveContainer $dst                        # and the game's own reading rule must accept the copy
            if ($ok -and -not $back.Problems.Count -and $back.Name -eq $c.Name) { $r.Imported += $c; $r.Verified += $n } else { $r.Failed += $c.Name; try { Remove-VcTree $dst } catch {} }
        }
        $r.Ok = ($r.Failed.Count -eq 0 -and ($r.Imported.Count + $r.Kept.Count) -gt 0)
        $r.Message = if ($r.Ok) { "$($r.Imported.Count) save(s) copied and checked ($($r.Verified) files identical)" + $(if ($r.Kept.Count) { "; $($r.Kept.Count) existing kept" }) } else { 'the import did not finish cleanly' }
    } catch { $r.Message = "import failed: $($_.Exception.Message) [line $($_.InvocationInfo.ScriptLineNumber): $($_.InvocationInfo.Line.Trim())]" }
    return [pscustomobject]$r
}

# Deletes the ORIGINAL containers that were imported and verified, nothing else, and the empty folders above them up to the saves root.
function Remove-VcImportedOriginals($Result, [string]$SourceRoot) {
    $removed = 0
    if (-not $Result -or -not $Result.Ok) { return 0 }
    $rootFull = (Resolve-Path -LiteralPath $SourceRoot).Path.TrimEnd('\')
    foreach ($c in $Result.Imported) {
        $d = (Resolve-Path -LiteralPath $c.Dir -ErrorAction SilentlyContinue)
        if (-not $d -or -not $d.Path.StartsWith($rootFull + '\', [StringComparison]::OrdinalIgnoreCase)) { continue }          # never outside the chosen saves
        Remove-Item -LiteralPath $d.Path -Recurse -Force; $removed++
        $p = Split-Path $d.Path -Parent
        while ($p.Length -gt $rootFull.Length -and -not (Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue | Select-Object -First 1)) { Remove-Item -LiteralPath $p -Force; $p = Split-Path $p -Parent }
    }
    if (Test-Path -LiteralPath $rootFull) { if (-not (Get-ChildItem -LiteralPath $rootFull -Force -ErrorAction SilentlyContinue | Select-Object -First 1)) { Remove-Item -LiteralPath $rootFull -Force } }
    return $removed
}

# the per-card folder name, as launcher\start-game.ps1 builds it from `vicecity adapters` (vendor + model: "Nvidia 3050", "AMD 6700 XT")
function Get-VcCardFolderName([string]$RawName, [string]$VendorId) {
    $vendor = switch ($VendorId.ToLowerInvariant()) { '0x10de' { 'Nvidia' } 'nvidia' { 'Nvidia' } '0x1002' { 'AMD' } 'amd' { 'AMD' } '0x8086' { 'Intel' } 'intel' { 'Intel' } default { 'GPU' } }
    $model = ($RawName -replace '\(R\)|\(TM\)|NVIDIA|AMD|Intel|GeForce|Radeon|Graphics|\bRTX\b|\bGTX\b|\bRX\b|\bArc\b|\bwith\b.*', ' ' -replace '\s+', ' ').Trim()
    return ("$vendor $model").Trim()
}
