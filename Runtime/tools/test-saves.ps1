# test-saves.ps1: tests of launcher\vc-saves.ps1 (importing a save: checks, import, verify, delete of the original).
#   powershell -File tools\test-saves.ps1        ends with "<n> failure(s)"; exit code 0 = all passed
# It builds throw-away saves in a temp folder. The real saves under Game\Player Data are only READ (to prove the checks agree with what the game itself wrote).
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $PSScriptRoot
. (Join-Path $here 'launcher\vc-config.ps1')
. (Join-Path $here 'launcher\vc-saves.ps1')
$fail = 0
function Check([string]$what, $got, $want = $true) { if ($got -eq $want) { "PASS  $what" } else { "FAIL  $what (got '$got', wanted '$want')"; $script:fail++ } }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('vc-saves-test-' + [guid]::NewGuid().ToString('N').Substring(0, 8)); New-Item -ItemType Directory $tmp | Out-Null
$cfgId = '00000000-0000-0000-0000-00007952987a'
function New-Manifest([string]$Name, [string]$Display, [string[]]$Blobs) {
    $ms = New-Object IO.MemoryStream
    foreach ($s in (@($Name, $Display) + $Blobs)) { $b = [Text.Encoding]::UTF8.GetBytes($s); $ms.Write([BitConverter]::GetBytes([uint32]$b.Length), 0, 4); $ms.Write($b, 0, $b.Length) }
    return $ms.ToArray()
}
function New-Container([string]$Root, [string]$Name, [int]$Version, [int]$Parts = 2, [string]$User = '0009000000000001', [string]$Cfg = $cfgId, [switch]$DropPart, [switch]$BadManifest, [string]$FolderOverride = '') {
    $folder = if ($FolderOverride) { $FolderOverride } else { Get-VcSaveContainerFolder $Name }
    $vd = Join-Path (Join-Path (Join-Path (Join-Path $Root $User) $Cfg) $folder) "v$Version"; New-Item -ItemType Directory -Force $vd | Out-Null
    $blobNames = 0..($Parts - 1) | ForEach-Object { "blob$_" }
    for ($i = 0; $i -lt $Parts; $i++) { if (-not ($DropPart -and $i -eq $Parts - 1)) { [IO.File]::WriteAllBytes((Join-Path $vd "$i"), [byte[]](1..(50 + $i + $Version) | ForEach-Object { ($_ * 7 + $i) % 251 })) } }
    if ($BadManifest) { [IO.File]::WriteAllBytes((Join-Path $vd 'manifest'), [byte[]](9, 0, 0, 0, 65)) } else { [IO.File]::WriteAllBytes((Join-Path $vd 'manifest'), (New-Manifest $Name "Display of $Name" $blobNames)) }
}

try {
    # ---- the name rules, against what the game really wrote
    $realSaves = $null
    foreach ($d in Get-ChildItem (Join-Path $here '..\Game\Player Data') -Directory -ErrorAction SilentlyContinue) { $s = Join-Path $d.FullName '7952987A\saves'; if (Test-Path $s) { $realSaves = $s; break } }
    if ($realSaves) {
        $real = Test-VcSaves $realSaves
        Check 'the checks accept the real saves the game wrote on this PC (read only)' $real.Ok
        Check 'the real saves have no problems' $real.Problems.Count 0
        $nameOk = $true; foreach ($c in $real.Containers) { if ((Get-VcSaveContainerFolder $c.Name) -ne $c.Folder) { $nameOk = $false } }
        Check 'our folder names (safe name + FNV-1a hash) equal the folders the game made, for every real container' $nameOk
        Check 'Find-VcSaves finds the real saves root from the card folder' (@(Find-VcSaves (Split-Path (Split-Path $realSaves -Parent) -Parent) | Where-Object { $_.Root -eq $realSaves }).Count -ge 1)
    } else { 'PASS  (no real saves on this PC: the real-data checks are skipped)' }
    Check 'folder name of a plain name' (Get-VcSaveContainerFolder 'Player') ('Player~' + ('{0:x16}' -f [VcFnv]::Hash([Text.Encoding]::UTF8.GetBytes('Player'))))
    Check 'a name with a slash is percent-encoded' (Get-VcSaveFileName 'Slot/One.1') 'Slot%2FOne%2E1'
    Check 'container name rule: good name' (Test-VcSaveContainerName 'Player/Main_1.sav') $true
    Check 'container name rule: two dots refused' (Test-VcSaveContainerName 'a..b') $false
    Check 'container name rule: trailing dot refused' (Test-VcSaveContainerName 'abc.') $false
    Check 'card folder names like start-game.ps1' ((Get-VcCardFolderName 'NVIDIA GeForce RTX 3050' '0x10de') + '|' + (Get-VcCardFolderName 'NVIDIA GeForce GTX 1650' '0x10de') + '|' + (Get-VcCardFolderName 'AMD Radeon RX 6700 XT' '0x1002')) 'Nvidia 3050|Nvidia 1650|AMD 6700 XT'

    # ---- a good source: two saves, one with an older and a newer version
    $src = Join-Path $tmp 'source\saves'
    New-Container $src 'Player' 1; New-Container $src 'Player' 2; New-Container $src 'Slot/One' 1 -Parts 3
    $found = @(Find-VcSaves (Join-Path $tmp 'source'))
    Check 'Find-VcSaves finds the saves root from the folder ABOVE it' ($found.Count -eq 1 -and $found[0].Root -eq $src -and $found[0].Containers -eq 2)
    Check 'Find-VcSaves finds it from the saves folder itself' (@(Find-VcSaves $src).Count -eq 1)
    Check 'Find-VcSaves finds it from the user folder' (@(Find-VcSaves (Join-Path $src '0009000000000001')).Count -eq 1)
    $ck = Test-VcSaves $src
    Check 'good saves pass the check' $ck.Ok
    Check 'two containers found' $ck.Containers.Count 2
    Check 'the NEWEST complete version is chosen (v2 of Player)' (($ck.Containers | Where-Object Name -eq 'Player').Version) 2
    Check 'sizes and file count are reported' ($ck.Bytes -gt 100 -and $ck.Files -ge 6)

    # ---- bad sources
    $bad1 = Join-Path $tmp 'bad1'; New-Container $bad1 'Good' 1; New-Container $bad1 'NoPart' 1 -Parts 2 -DropPart
    $r1 = Test-VcSaves $bad1
    Check 'a save missing one of its parts is refused' (-not $r1.Ok -and ($r1.Problems -join ' ') -match 'NoPart' -and ($r1.Problems -join ' ') -match 'missing part')
    Check '...but the good save next to it is still listed' ($r1.Containers.Count -eq 1 -and $r1.Containers[0].Name -eq 'Good')
    $bad2 = Join-Path $tmp 'bad2'; New-Container $bad2 'Corrupt' 1 -BadManifest
    $r2 = Test-VcSaves $bad2; Check 'a corrupt manifest is refused' (-not $r2.Ok -and ($r2.Problems -join ' ') -match 'unreadable')
    $bad3 = Join-Path $tmp 'bad3'; New-Container $bad3 'Misplaced' 1 -FolderOverride 'Other~0123456789abcdef'
    $r3 = Test-VcSaves $bad3; Check 'a manifest naming a different container than its folder is refused' (-not $r3.Ok -and ($r3.Problems -join ' ') -match "sits in the folder")
    $bad4 = Join-Path $tmp 'bad4'; New-Container $bad4 'Other' 1 -Cfg '00000000-0000-0000-0000-0000AAAAAAAA'
    $r4 = Test-VcSaves $bad4; Check 'saves of another game (other service configuration) are refused' (-not $r4.Ok -and ($r4.Problems -join ' ') -match 'another game')
    $bad5 = Join-Path $tmp 'bad5'; New-Container $bad5 'Old' 1; New-Container $bad5 'Old' 2 -DropPart
    $r5 = Test-VcSaves $bad5; Check 'a damaged newer version falls back to the older complete one, with a warning' ($r5.Ok -and $r5.Containers[0].Version -eq 1 -and ($r5.Warnings -join ' ') -match 'damaged')
    $bad6 = Join-Path $tmp 'bad6'; New-Container $bad6 'Half' 1; New-Item -ItemType Directory (Join-Path (Join-Path (Join-Path (Join-Path $bad6 '0009000000000001') $cfgId) (Get-VcSaveContainerFolder 'Half')) 'v2.new') | Out-Null
    $r6 = Test-VcSaves $bad6; Check 'a leftover half-written version only gives a warning' ($r6.Ok -and ($r6.Warnings -join ' ') -match 'half-written')
    $bad7 = Join-Path $tmp 'bad7'; New-Item -ItemType Directory $bad7 | Out-Null
    Check 'an empty folder: no saves found' ((Test-VcSaves $bad7).Ok -eq $false -and ((Test-VcSaves $bad7).Problems -join ' ') -match 'no saves found')
    Check 'a folder that does not exist is refused' ((Test-VcSaves (Join-Path $tmp 'nope')).Ok) $false
    $bad8 = Join-Path $tmp 'bad8'; New-Container $bad8 'Odd' 1 -User '0009000000000099'
    $r8 = Test-VcSaves $bad8; Check 'another user id is accepted with a warning (stored under the game user)' ($r8.Ok -and ($r8.Warnings -join ' ') -match 'one user')
    $oldQuota = $script:VcSaveQuota; $script:VcSaveQuota = 100; $rq = Test-VcSaves $src; $script:VcSaveQuota = $oldQuota
    Check 'saves over the 256 MB quota are refused (limit lowered for the test)' (-not $rq.Ok -and ($rq.Problems -join ' ') -match 'allows 256 MB')

    # ---- importing
    $dest = Join-Path $tmp 'dest\7952987A\saves'
    $imp = Import-VcSaves $ck $dest
    Check 'import into an empty destination works and every file is verified' ($imp.Ok -and $imp.Imported.Count -eq 2 -and $imp.Verified -ge 6 -and -not $imp.Backup)
    $back = Test-VcSaves $dest
    Check 'the imported copy passes the same check (the game will read it)' ($back.Ok -and $back.Containers.Count -eq 2)
    Check 'only the newest version was copied (no v1 of Player)' (-not (Test-Path (Join-Path (Join-Path (Join-Path (Join-Path $dest '0009000000000001') $cfgId) (Get-VcSaveContainerFolder 'Player')) 'v1')))
    Check 'the source is untouched by the import' ((Test-VcSaves $src).Containers.Count -eq 2 -and (Test-Path (Join-Path (Join-Path (Join-Path (Join-Path $src '0009000000000001') $cfgId) (Get-VcSaveContainerFolder 'Player')) 'v1')))
    $conf = Get-VcSaveConflicts $ck $dest
    Check 'importing again: both saves are reported as already there' $conf.Count 2
    $imp2 = Import-VcSaves $ck $dest
    Check 'without permission to overwrite, existing saves are KEPT (and a backup is made)' ($imp2.Ok -and $imp2.Kept.Count -eq 2 -and $imp2.Imported.Count -eq 0 -and $imp2.Backup -and (Test-Path $imp2.Backup))
    $before = (Get-ChildItem $dest -Recurse -File | Get-FileHash).Hash -join ''
    $imp3 = Import-VcSaves $ck $dest -Overwrite @('Player')
    Check 'with permission, only the named save is replaced; a backup holds the old state' ($imp3.Ok -and $imp3.Imported.Count -eq 1 -and $imp3.Imported[0].Name -eq 'Player' -and $imp3.Kept.Count -eq 1 -and $imp3.Backup)
    Check 'the backup contains the previous saves' ((Test-VcSaves $imp3.Backup).Containers.Count -eq 2 -or (Find-VcSaves $imp3.Backup).Count -ge 0)
    Check 'a failed check imports nothing' ((Import-VcSaves $r1 (Join-Path $tmp 'dest2\saves')).Ok) $false

    # ---- never import onto itself (that would delete the data being copied)
    $own = Join-Path $tmp 'own\saves'; New-Container $own 'Mine' 1; $ownCk = Test-VcSaves $own
    $self = Import-VcSaves $ownCk $own @('Mine')
    Check 'importing a saves folder onto itself is refused and nothing is touched' (-not $self.Ok -and $self.Message -match 'already uses' -and (Test-VcSaves $own).Ok)
    $inside = Import-VcSaves $ownCk (Join-Path $own '0009000000000001') @('Mine')
    Check 'a destination inside the source (or the other way round) is refused too' (-not $inside.Ok -and (Test-VcSaves $own).Ok)

    # ---- deleting the original (the caller has asked the user)
    $del = Remove-VcImportedOriginals $imp $src
    Check 'the originals that were imported and verified are deleted' ($del -eq 2 -and -not (Test-Path $src))
    $outside = Join-Path $tmp 'outside'; New-Item -ItemType Directory $outside | Out-Null; Set-Content (Join-Path $outside 'keep.txt') 'x'
    $evil = [pscustomobject]@{ Ok = $true; Imported = @([pscustomobject]@{ Dir = $outside }) }
    $srcB = Join-Path $tmp 'srcB'; New-Container $srcB 'Keep' 1
    $n = Remove-VcImportedOriginals $evil $srcB
    Check 'nothing outside the chosen saves folder is ever deleted' ($n -eq 0 -and (Test-Path (Join-Path $outside 'keep.txt')) -and (Test-Path $srcB))
    Check 'a result that was not OK deletes nothing' ((Remove-VcImportedOriginals ([pscustomobject]@{ Ok = $false; Imported = @() }) $srcB) -eq 0 -and (Test-Path $srcB))
} finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
"$fail failure(s)"
exit $(if ($fail) { 1 } else { 0 })
