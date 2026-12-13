# patch-watch.ps1: the MORNING CHECK for new upstream patches. It downloads only what is new, never whole repos again.
#   patch-watch.ps1                      check every repo in repos.txt once per day (skips if already done today)
#   patch-watch.ps1 -Force               check now, even if it ran today
#   patch-watch.ps1 -Only dxvk           check just that repo
#   patch-watch.ps1 -List                show the ledger (patches.txt): what is pending, kept, removed
#   patch-watch.ps1 -Review <repo> -Verdict keep|remove -Note "why"    record the decision for all pending patches of a repo
#   patch-watch.ps1 -InstallDaily        scheduled task ViceCityRepoUpdate: this check every day at 09:00
# A watched repo that is not on this PC is first cloned shallowly from its url (BOOTSTRAP: nothing travels with the repository; the list
# of repos and urls is repos.txt). Each patch also gets <repo>.map.txt: the upstream files that have a counterpart in OUR tree
# (larp-gpu -> vicecity-gpu, darner-shader -> vicecity-shader, apps/larp -> apps/vicecity) so the AI knows where it lands.
# What it does for each repo with a git remote: git fetch; if the remote has new commits, it saves the change as
#   AI Files\Research\Patches\<date>\<repo>.patch (names only if the patch is over 5 MB), adds a line to patches.txt with
#   status "pending", then brings the clone up to date. An AI then READS each pending patch fully, remembers what it
#   learned, and while it does the normal code/test/debug loop decides: keep (useful for our Low/Mid/High and
#   AMD/NVIDIA/Intel/Mac pipeline: use it) or remove (not useful: say why). -Review writes that decision; "remove" also
#   deletes the saved patch file. Nothing in GitHub\ is ever pushed to git.
param([switch]$Force, [string]$Only = '', [switch]$List, [string]$Review = '', [ValidateSet('keep', 'remove')][string]$Verdict = '', [string]$Note = '', [switch]$InstallDaily)
$ErrorActionPreference = 'Continue'
$env:GIT_TERMINAL_PROMPT = '0'; $env:GCM_INTERACTIVE = 'never'      # git never opens a login window or waits for one (check-git-login.ps1 tells the AI to ask the user to sign in)
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$ai = Join-Path $root 'AI Files\Research'
$index = Join-Path $ai 'Repo lists\repos.txt'
. (Join-Path $PSScriptRoot 'repo-status-lib.ps1')
# ---- the PORT MAP: which of OUR files a changed upstream file corresponds to ---------------------------------------------------------
# The upstream projects (larp, darner, victory, ...) are forks of one runtime; ours renamed the crates: larp-gpu -> vicecity-gpu,
# darner-shader -> vicecity-shader, apps/larp -> apps/vicecity. A patch is only useful if the AI can see at once WHERE it lands.
$program = Join-Path $root 'Runtime\source'
function Get-OurCounterpart([string]$Up) {
    $p = $Up -replace '\\', '/'
    if ($p -match '^(.*/)?crates/(larp|darner|victory|vic|dilih|bandaid)-([a-z0-9_]+)/(.+)$') { $ours = "crates/vicecity-$($Matches[3])/$($Matches[4])" }
    elseif ($p -match '^(.*/)?apps/(larp|darner|victory|vic)/(.+)$') { $ours = "apps/vicecity/$($Matches[3])" }
    else { return [pscustomobject]@{ Status = 'other'; Ours = '' } }          # docs, CI, scripts, locales, tests outside crates: no counterpart rule
    $exists = Test-Path (Join-Path $program ($ours -replace '/', '\'))
    [pscustomobject]@{ Status = $(if ($exists) { 'ours-has-it' } else { 'ours-missing' }); Ours = $ours }
}
function Write-PortMap([string]$MapFile, [string[]]$Names) {
    $rows = foreach ($n in $Names) { $c = Get-OurCounterpart $n; "{0}`t{1}`t{2}" -f $c.Status, $n, $c.Ours }
    $has = @($rows | Where-Object { $_ -like 'ours-has-it*' }).Count; $miss = @($rows | Where-Object { $_ -like 'ours-missing*' }).Count; $oth = @($rows | Where-Object { $_ -like 'other*' }).Count
    @("# port map: $has changed file(s) have a counterpart in ours (READ THESE FIRST), $miss are new here (a new feature: judge it), $oth are docs/CI/other.", "# status<TAB>upstream file<TAB>our file") + ($rows | Sort-Object) | Set-Content $MapFile -Encoding UTF8
    return [pscustomobject]@{ Has = $has; Missing = $miss; Other = $oth }
}
$ledger = Join-Path $ai 'Patches\patches.txt'
$stamp = Join-Path $ai 'Patches\patch-watch-last.txt'
$header = "date`trepo`tfrom`tto`tfiles`tpatch`tstatus`tnote"
if (-not (Test-Path $ledger)) { $header | Set-Content $ledger -Encoding UTF8 }
if ($InstallDaily) {
    $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    $trg = New-ScheduledTaskTrigger -Daily -At 9:00
    $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName 'ViceCityRepoUpdate' -Action $act -Trigger $trg -Settings $set -Force | Out-Null
    'task ViceCityRepoUpdate: patch-watch every day at 09:00'; return
}
if ($List) { Get-Content $ledger; return }
if ($Review) {
    if (-not $Verdict) { throw 'give -Verdict keep or remove' }
    $n = 0
    $rows = Get-Content $ledger | ForEach-Object {
        $f = $_ -split "`t"
        if ($f.Count -ge 8 -and $f[1] -eq $Review -and $f[6] -eq 'pending') {
            $f[6] = $Verdict; $f[7] = $Note; $n++
            if ($Verdict -eq 'remove' -and (Test-Path $f[5])) { Remove-Item $f[5] -Force }
            $f -join "`t"
        } else { $_ }
    }
    $rows | Set-Content $ledger -Encoding UTF8
    "$n pending patch(es) of $Review marked $Verdict"; return
}
$today = Get-Date -Format 'yyyy-MM-dd'
if (-not $Force -and -not $Only -and (Test-Path $stamp) -and ((Get-Content $stamp -TotalCount 1) -eq $today)) { "already checked today ($today); use -Force to check again"; return }
$outDir = Join-Path $ai "Patches\$today"
$found = 0; $checked = 0; $booted = 0
foreach ($line in (Get-Content $index | Select-Object -Skip 1)) {
    $f = $line -split "`t"; $name = $f[1]; $group = $f[2]
    if ($Only -and $name -ne $Only) { continue }
    if (-not (Test-VcRepoWatched $name)) { continue }                       # used-up, dropped or removed repos are not watched (they would only grow)
    $dir = Join-Path $root "GitHub\Repos\$group\$name"
    if (-not (Test-Path (Join-Path $dir '.git'))) {
        # BOOTSTRAP: a watched repo that is not on this PC is cloned shallowly from its url in repos.txt; its tip is then the baseline
        # (nothing to compare yet). This is what makes a fresh download work: no old clones travel with the repository.
        $url = $f[3]
        if (-not $url -or $url -notmatch '^(https?|git|file)') { continue }
        New-Item -ItemType Directory -Force (Split-Path $dir -Parent) | Out-Null
        $null = git clone --depth 1 --quiet $url $dir 2>&1
        if (Test-Path (Join-Path $dir '.git')) { $booted++; $checked++; "BOOT  $name  cloned at $(git -C $dir rev-parse --short HEAD) (baseline: the next morning compares against this)"; $ledgerRow = $null }
        else { "BOOT  $name  could not be cloned from $url (offline? the next run tries again)" }
        continue
    }
    $remote = git -C $dir remote 2>$null
    if (-not $remote) { continue }
    $checked++
    $null = git -C $dir fetch --quiet 2>&1
    $from = (git -C $dir rev-parse HEAD 2>$null); $to = (git -C $dir rev-parse '@{u}' 2>$null)
    if (-not $to -or $from -eq $to) { continue }
    $names = @(git -C $dir diff --name-only $from $to 2>$null)
    New-Item -ItemType Directory -Force $outDir | Out-Null
    $patch = Join-Path $outDir "$name.patch"
    git -C $dir diff $from $to 2>$null | Out-File $patch -Encoding utf8
    if ((Get-Item $patch).Length -gt 5MB) { $names | Out-File $patch -Encoding utf8; Add-Content $patch "`n(patch over 5 MB: only the changed file names are saved; read them in the clone after the update)" }
    $map = Write-PortMap (Join-Path $outDir "$name.map.txt") $names
    $null = git -C $dir merge --ff-only '@{u}' 2>&1
    $now = git -C $dir rev-parse --short HEAD
    Add-Content $ledger ("{0}`t{1}`t{2}`t{3}`t{4}`t{5}`tpending`t" -f $today, $name, $from.Substring(0, 8), $now, $names.Count, $patch)
    Add-Content (Join-Path $ai 'Repo lists\updates.txt') ("{0}  {1}  {2} -> {3}  ({4} file(s) changed; patch saved, status pending)" -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $name, $from.Substring(0, 8), $now, $names.Count)
    "NEW  $name  $($from.Substring(0, 8)) -> $now  ($($names.Count) files: $($map.Has) have a counterpart in ours, $($map.Missing) are new here, $($map.Other) other)  patch: $patch  map: $(Join-Path $outDir "$name.map.txt")"
    $found++
}
if (-not $Only) { $today | Set-Content $stamp }
"checked $checked repo(s); $booted cloned fresh; $found with new patches."
$pending = @(Get-Content $ledger | Select-Object -Skip 1 | Where-Object { ($_ -split "`t")[6] -eq 'pending' })
if ($pending.Count) { "PENDING DECISIONS: $($pending.Count). Read each patch file fully, then: patch-watch.ps1 -Review <repo> -Verdict keep|remove -Note ""why""" } else { 'nothing pending' }
