# pull-repo.ps1: download a reference repository into <root>\GitHub\Repos\<group>\<name> and record it in the index.
#   AI Files\Tools\pull-repo.ps1 -Url https://github.com/doitsujin/dxvk -Group "Translators and Emulators" -Why "D3D11/9 to Vulkan: how they batch and cache shaders"
#   AI Files\Tools\pull-repo.ps1 -Url <url> -Name myname -Full      full history instead of the default shallow clone
#   AI Files\Tools\pull-repo.ps1 -Update dxvk                       git pull an already pulled repo and refresh its index line
#   AI Files\Tools\pull-repo.ps1 -List                              show the index (AI Files\Research\Repo lists\repos.txt)
#   AI Files\Tools\pull-repo.ps1 -UpdateAll                refresh EVERY pulled repo; new commits are listed in AI Files\Research\Repo lists\updates.txt
#   AI Files\Tools\pull-repo.ps1 -Status                             the migration ledger (repo-status.txt): status, size, what was taken, what is left
#   AI Files\Tools\pull-repo.ps1 -SetStatus <name> -State pending|reference|used-up|dropped [-Taken "..." -Left "..."]
#   AI Files\Tools\pull-repo.ps1 -Remove <name> [-Yes] [-Force]    delete a used-up or dropped repo (asks first; a repo with no remote also needs -Force: it is the only copy)
#   AI Files\Tools\pull-repo.ps1 -InstallDaily             scheduled task "ViceCityRepoUpdate": -UpdateAll every day at 09:00 (and after a missed start)\n# Everything goes to GitHub (never pushed to git: only its .gitkeep). The index file is plain text, one line per
# repo:  date <TAB> name <TAB> group <TAB> url <TAB> commit <TAB> why. Groups (= folders in Repos): the four numbered ones, or a new name (AI Files\Research\Read me first.txt). Read the code with the grep/read tools on that folder.
param([string]$Url = '', [string]$Name = '', [string]$Group = 'Other', [string]$Why = '', [switch]$Full, [string]$Update = '', [switch]$List, [switch]$UpdateAll, [switch]$InstallDaily,
      [switch]$Status, [string]$SetStatus = '', [string]$State = '', [string]$Taken = $null, [string]$Left = $null, [string]$Remove = '', [switch]$Yes, [switch]$Force)
$ErrorActionPreference = 'Stop'
$env:GIT_TERMINAL_PROMPT = '0'; $env:GCM_INTERACTIVE = 'never'      # git never opens a login window or waits for one (check-git-login.ps1 tells the AI to ask the user to sign in)
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$pulls = Join-Path $root 'GitHub'
$indexDir = Join-Path $root 'AI Files\Research'                                    # repos.txt and updates.txt sit in AI Files\Research\Repo lists\
$index = Join-Path $indexDir 'Repo lists\repos.txt'
New-Item -ItemType Directory -Force -Path $indexDir | Out-Null
if (-not (Test-Path $index)) { "date`tname`tgroup`turl`tcommit`twhy" | Set-Content $index -Encoding UTF8 }
if ($List) { Get-Content $index; return }
. (Join-Path $PSScriptRoot 'repo-status-lib.ps1')
if ($SetStatus) {
    if (-not $State) { throw 'give -State pending, reference, used-up or dropped' }
    if (-not (Get-VcRepoDir $SetStatus)) { throw "no pulled repo named $SetStatus in $index" }
    Set-VcRepoStatus $SetStatus $State $Taken $Left
    "$SetStatus : $State"; return
}
if ($Status) {
    $ledger = Read-VcRepoLedger; $total = 0; $free = 0
    foreach ($line in (Get-Content $index | Select-Object -Skip 1)) {
        $f = $line -split "`t"; $name = $f[1]; $dir = Get-VcRepoDir $name
        $mb = if ($dir -and (Test-Path $dir)) { [math]::Round((Get-ChildItem $dir -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1MB) } else { 0 }
        $e = if ($ledger.Contains($name)) { $ledger[$name] } else { [pscustomobject]@{ Status = 'pending'; Taken = ''; Left = '' } }
        $total += $mb; if ($e.Status -in 'used-up', 'dropped') { $free += $mb }
        '{0,-10} {1,7} MB  {2,-34} taken: {3} | left: {4}' -f $e.Status, $mb, $name, $e.Taken, $e.Left
    }
    "total $total MB; removable now (used-up or dropped): $free MB"; return
}
if ($Remove) {
    $st = Get-VcRepoStatus $Remove; $dir = Get-VcRepoDir $Remove
    if (-not $dir) { throw "no pulled repo named $Remove in $index" }
    if ($st -notin 'used-up', 'dropped') { throw "$Remove is '$st': only a used-up or dropped repo may be removed (pull-repo.ps1 -SetStatus $Remove -State used-up -Taken ... first)" }
    if (-not (Test-Path $dir)) { throw "$dir does not exist (already removed?)" }
    $hasRemote = (Test-Path (Join-Path $dir '.git')) -and [bool](git -C $dir remote 2>$null)
    if (-not $hasRemote -and -not $Force) { throw "$Remove has no git remote: this folder is the ONLY copy. Use -Force if you are sure." }
    $mb = [math]::Round((Get-ChildItem $dir -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1MB)
    if (-not $Yes) { $a = (Read-Host "Delete $dir ($mb MB, status $st)? [y/N]").Trim(); if ($a -notmatch '^[yY]') { 'not removed'; return } }
    cmd /c rd /s /q "$dir"
    if (Test-Path $dir) { throw "could not remove $dir completely" }
    Set-VcRepoStatus $Remove 'removed'
    (Get-Content $index | Where-Object { ($_ -split "`t")[1] -ne $Remove }) | Set-Content $index -Encoding UTF8      # the index lists what exists; the ledger and removed.txt keep the record
    Add-Content (Join-Path $indexDir 'Repo lists\removed.txt') ("{0}`t{1}`t{2} MB`twas {3}`tremote: {4}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $Remove, $mb, $st, $hasRemote)
    "removed $Remove ($mb MB)"; return
}
function Add-Line($n, $g, $u, $c, $w) {
    $kept = @(Get-Content $index | Where-Object { ($_ -split "`t")[1] -ne $n })      # one line per repo
    $kept + ("{0}`t{1}`t{2}`t{3}`t{4}`t{5}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $n, $g, $u, $c, $w) | Set-Content $index -Encoding UTF8
}
if ($InstallDaily) {
    $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -UpdateAll"
    $trg = New-ScheduledTaskTrigger -Daily -At 9:00
    $set = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName 'ViceCityRepoUpdate' -Action $act -Trigger $trg -Settings $set -Force | Out-Null
    'task ViceCityRepoUpdate: every day at 09:00'
    return
}
if ($UpdateAll) {
    $ErrorActionPreference = 'Continue'      # git writes progress to stderr; that is not an error
    $report = Join-Path $indexDir 'Repo lists\updates.txt'
    $names = @(Get-Content $index | Select-Object -Skip 1 | ForEach-Object { ($_ -split "`t")[1] } | Where-Object { Test-VcRepoWatched $_ })   # watched only: not used-up, dropped or removed
    foreach ($n in $names) {
        $row = (Get-Content $index | Where-Object { ($_ -split "`t")[1] -eq $n } | Select-Object -First 1) -split "`t"
        $dir = Join-Path $pulls "Repos\$($row[2])\$n"
        if (-not (Test-Path (Join-Path $dir '.git'))) { "$n : no clone at $dir"; continue }
        $before = git -C $dir rev-parse --short HEAD
        $null = git -C $dir pull --ff-only 2>&1
        $after = git -C $dir rev-parse --short HEAD
        if ($before -ne $after) {
            $count = (git -C $dir rev-list --count "$before..$after" 2>$null)
            $line = "{0}  {1}  {2} -> {3}  ({4} new commit(s))" -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $n, $before, $after, $count
            Add-Content $report $line; $line
            (Get-Content $index) | ForEach-Object { if (($_ -split "`t")[1] -eq $n) { $f = $_ -split "`t"; $f[0] = Get-Date -Format 'yyyy-MM-dd HH:mm'; $f[4] = $after; $f -join "`t" } else { $_ } } | Set-Content $index -Encoding UTF8
        } else { "$n : up to date ($after)" }
    }
    return
}if ($Update) {
    $ErrorActionPreference = 'Continue'
    $old = (Get-Content $index | Where-Object { ($_ -split "`t")[1] -eq $Update } | Select-Object -First 1) -split "`t"
    if (-not $old -or $old.Count -lt 6) { throw "no pulled repo named $Update in $index" }
    $dir = Join-Path $pulls "Repos\$($old[2])\$Update"
    if (-not (Test-Path (Join-Path $dir '.git'))) { throw "no clone at $dir" }
    git -C $dir pull --ff-only 2>&1 | Select-Object -Last 2
    $c = (git -C $dir rev-parse --short HEAD)
    Add-Line $Update $old[2] $old[3] $c $old[5]
    "updated $Update to $c"
    return
}
if (-not $Url) { throw 'give -Url <git url>, -Update <name> or -List' }
if (-not $Name) { $Name = ($Url.TrimEnd('/') -split '/')[-1] -replace '\.git$', '' }
$Group = ($Group -replace '[\\/:*?"<>|]', ' ').Trim()
$dir = Join-Path $pulls "Repos\$Group\$Name"
New-Item -ItemType Directory -Force -Path (Split-Path $dir -Parent) | Out-Null
if (Test-Path $dir) { throw "$dir exists already (use -Update $Name, or delete the folder yourself)" }
$gitArgs = @('clone', '--quiet')
if (-not $Full) { $gitArgs += @('--depth', '1') }
git @gitArgs $Url $dir 2>&1 | Select-Object -Last 3
if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $dir '.git'))) { throw "clone of $Url failed" }
$c = (git -C $dir rev-parse --short HEAD)
Add-Line $Name $Group $Url $c $Why
$mb = [math]::Round((Get-ChildItem $dir -Recurse -File -Force -EA SilentlyContinue | Measure-Object Length -Sum).Sum / 1MB)
"pulled $Name ($c, $mb MB) into $dir; indexed in $index"
