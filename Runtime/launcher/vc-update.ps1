# vc-update.ps1: "is there a newer version of ViceCity in the repository?" for the launcher. Dot-source it (needs vc-config.ps1 first):
#   Get-VcUpdateStatus [workspace]   look at the repository this folder came from (git fetch) and say whether it is behind
#   Install-VcUpdate [workspace]     git pull --ff-only, then flag what the update makes necessary (program rebuild, graphics cache)
#   Set-VcUpdateFlags <changed files>   the flags alone (used by Install-VcUpdate; tests call it)
# EVERY git call here is non-interactive and has a hard time limit: no login window, no waiting forever. If the repository is private
# and nobody is signed in to GitHub on this PC, the answer is State = NoAccess and a sentence that tells the user what to do.
# States: UpToDate | Behind | Ahead | NoGit | NotARepo | NoRemote | Offline | NoAccess
# Flags written to config\vicecity.ini: update_needs_build = yes (program code changed: run "Install and build"),
# update_cache_check = yes (the graphics cache may need a rebuild: the launcher shows the cache button in Settings until it is built).

function Find-VcGit {
    $c = Get-Command git -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    foreach ($p in (Join-Path $env:ProgramFiles 'Git\cmd\git.exe'), (Join-Path ${env:ProgramFiles(x86)} 'Git\cmd\git.exe')) { if ($p -and (Test-Path $p)) { return $p } }
    return $null
}

# Runs git in $Repo without ever asking for anything. Returns @{ Exit; Out; TimedOut }. -1 = could not start.
function Invoke-VcGit([string]$Repo, [string[]]$GitArgs, [int]$TimeoutMs = 25000) {
    $git = Find-VcGit
    if (-not $git) { return @{ Exit = -1; Out = 'git is not installed'; TimedOut = $false } }
    $o = Join-Path ([IO.Path]::GetTempPath()) ('vc-git-' + [guid]::NewGuid().ToString('N') + '.out')
    $e = "$o.err"
    $old = @{}; foreach ($k in 'GIT_TERMINAL_PROMPT', 'GCM_INTERACTIVE', 'GIT_ASKPASS', 'SSH_ASKPASS') { $old[$k] = [Environment]::GetEnvironmentVariable($k) }
    try {
        $env:GIT_TERMINAL_PROMPT = '0'; $env:GCM_INTERACTIVE = 'never'; $env:GIT_ASKPASS = 'echo'; $env:SSH_ASKPASS = 'echo'
        $a = @('-C', $Repo) + $GitArgs
        $p = Start-Process -FilePath $git -ArgumentList ($a | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -NoNewWindow -PassThru -RedirectStandardOutput $o -RedirectStandardError $e
        $null = $p.Handle
        if (-not $p.WaitForExit($TimeoutMs)) { & taskkill.exe /T /F /PID $p.Id 2>&1 | Out-Null; return @{ Exit = -2; Out = 'timed out'; TimedOut = $true } }
        $text = ((Get-Content $o -Raw -ErrorAction SilentlyContinue) + "`n" + (Get-Content $e -Raw -ErrorAction SilentlyContinue)).Trim()
        return @{ Exit = $p.ExitCode; Out = $text; TimedOut = $false }
    } finally {
        foreach ($k in $old.Keys) { [Environment]::SetEnvironmentVariable($k, $old[$k]) }
        Remove-Item $o, $e -ErrorAction SilentlyContinue
    }
}

# ---- RELEASE MODE: a copy made by the installer or the portable zip has no .git; it updates from the Releases page instead ----
# Runtime\version.txt (written by make-release.ps1) says which version this copy is. The newest release is read from the repository's Releases
# (VICECITY_RELEASES_URL overrides the address: the tests use a local file). The update is the portable zip, checked against its SHA-256 (the digest GitHub records for the asset, or SHA256SUMS.txt), unpacked
# into a temporary folder, and put over this folder by update-apply.ps1 once the launcher has closed (profiles, saves, caches, settings stay).
$script:VcReleasesUrl = 'https://api.github.com/repos/TobyToadLive/Lowend_ViceCity/releases'

function Get-VcInstalledVersion([string]$Workspace) {
    $f = Join-Path $Workspace 'Runtime\version.txt'
    if (Test-Path $f) { return ((Get-Content $f -TotalCount 1 -ErrorAction SilentlyContinue) | Out-String).Trim() }
    return ''
}
function ConvertTo-VcVersion([string]$Text) {
    $m = [regex]::Match(("$Text").Trim(), '^[vV]?(\d+(\.\d+){0,3})')
    if (-not $m.Success) { return $null }
    $v = $m.Groups[1].Value; while (($v -split '\.').Count -lt 2) { $v += '.0' }
    try { return [version]$v } catch { return $null }
}
function Get-VcReleaseUrl { if ($env:VICECITY_RELEASES_URL) { return $env:VICECITY_RELEASES_URL } return $script:VcReleasesUrl }
# The list of releases (an array); throws on a network or access problem.
function Get-VcReleaseList {
    $url = Get-VcReleaseUrl
    if ($url -like 'file:*') { return @(Get-Content -Raw ([Uri]$url).LocalPath -ErrorAction Stop | ConvertFrom-Json) }
    $h = @{ 'User-Agent' = 'ViceCity-launcher'; Accept = 'application/vnd.github+json' }
    return @(Invoke-RestMethod -Uri $url -Headers $h -TimeoutSec 20 -UseBasicParsing)
}
function Save-VcDownload([string]$Url, [string]$Path) {
    if ($Url -like 'file:*') { Copy-Item ([Uri]$Url).LocalPath $Path -Force; return }
    Invoke-WebRequest -Uri $Url -OutFile $Path -UseBasicParsing -TimeoutSec 900 -Headers @{ 'User-Agent' = 'ViceCity-launcher' }
}
# The newest non-draft release: @{ Version; Release }, or $null.
function Get-VcNewestRelease([object[]]$List) {
    $best = $null
    foreach ($rel in $List) {
        if ($rel.draft) { continue }
        $v = ConvertTo-VcVersion $rel.tag_name
        if ($v -and (-not $best -or $v -gt $best.Version)) { $best = @{ Version = $v; Release = $rel } }
    }
    return $best
}
function Get-VcReleaseStatus([string]$Workspace) {
    $r = [ordered]@{ State = ''; Behind = 0; Ahead = 0; Message = ''; Remote = (Get-VcReleaseUrl); Latest = ''; Current = '' }
    $cur = Get-VcInstalledVersion $Workspace; $r.Current = $cur
    $curV = ConvertTo-VcVersion $cur
    if (-not $curV) { $r.State = 'NotARepo'; $r.Message = 'This copy has no version number, so updates can not be checked. Install the newest version from the Releases page.'; return [pscustomobject]$r }
    try { $list = Get-VcReleaseList }
    catch {
        $code = 0; try { $code = [int]$_.Exception.Response.StatusCode } catch {}
        if ($code -in 401, 403, 404) { $r.State = 'NoAccess'; $r.Message = 'Could not check for updates: the Releases page is not public yet (or needs a GitHub sign-in). Install a newer version from the Releases page by hand.' }
        else { $r.State = 'Offline'; $r.Message = 'Could not reach the Releases page (no internet?): updates were not checked.' }
        return [pscustomobject]$r
    }
    $best = Get-VcNewestRelease $list
    if (-not $best) { $r.State = 'UpToDate'; $r.Message = 'No release was found; nothing to update.'; return [pscustomobject]$r }
    $r.Latest = "$($best.Version)"
    if ($best.Version -gt $curV) { $r.State = 'Behind'; $r.Behind = 1; $r.Message = "An update is available: version $($best.Version) (you have $curV)." }
    else { $r.State = 'UpToDate'; $r.Message = "You have the newest version ($curV)." }
    return [pscustomobject]$r
}
# Downloads, verifies and unpacks the newest release, then starts update-apply.ps1 (it waits for this process to end).
# -NoApply: stop after unpacking and return the staging folder (tests).
function Install-VcReleaseUpdate([string]$Workspace, [switch]$NoApply) {
    $fail = { param($m) return @{ Ok = $false; Changed = @(); NeedsBuild = $false; Restart = $false; Message = "The update was not installed: $m" } }
    if (Get-Process vicecity, vicecity-x, vicecity-diag -ErrorAction SilentlyContinue) { return (& $fail 'the game is running. Close it first, then try again.') }
    $curV = ConvertTo-VcVersion (Get-VcInstalledVersion $Workspace)
    try { $best = Get-VcNewestRelease (Get-VcReleaseList) } catch { return (& $fail 'the Releases page could not be read.') }
    if (-not $best) { return @{ Ok = $true; Changed = @(); NeedsBuild = $false; Restart = $false; Message = 'Already up to date.' } }
    if ($curV -and $best.Version -le $curV) { return @{ Ok = $true; Changed = @(); NeedsBuild = $false; Restart = $false; Message = 'Already up to date.' } }
    $zipAsset = @($best.Release.assets | Where-Object { $_.name -like 'ViceCity-Portable-*.zip' }) | Select-Object -First 1
    $sumAsset = @($best.Release.assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' }) | Select-Object -First 1
    if (-not $zipAsset) { return (& $fail 'the release has no portable zip.') }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('vicecity-update-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $tmp | Out-Null
    try {
        # the expected checksum: the one GitHub records for the file (the asset's digest), or a SHA256SUMS.txt asset when a release has one
        $want = ''
        if ($zipAsset.digest -match '^sha256:([0-9a-fA-F]{64})$') { $want = $Matches[1].ToLower() }
        elseif ($sumAsset) {
            Save-VcDownload $sumAsset.browser_download_url (Join-Path $tmp 'SHA256SUMS.txt')
            $line = Get-Content (Join-Path $tmp 'SHA256SUMS.txt') | Where-Object { $_ -match [regex]::Escape($zipAsset.name) } | Select-Object -First 1
            $want = if ($line) { ($line -split '\s+')[0].ToLower() } else { '' }
        }
        Save-VcDownload $zipAsset.browser_download_url (Join-Path $tmp $zipAsset.name)
        $got = (Get-FileHash (Join-Path $tmp $zipAsset.name) -Algorithm SHA256).Hash.ToLower()
        if (-not $want -or $want -ne $got) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue; return (& $fail 'the download does not match its checksum (it may be damaged). Nothing was changed.') }
        $stage = Join-Path $tmp 'tree'
        Expand-Archive (Join-Path $tmp $zipAsset.name) $stage -Force
        if (-not (Test-Path (Join-Path $stage 'Runtime\bin\vicecity.exe')) -or -not (Test-Path (Join-Path $stage 'ViceCity.exe'))) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue; return (& $fail 'the downloaded package is incomplete. Nothing was changed.') }
    } catch {
        Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
        return (& $fail "the download failed ($($_.Exception.Message)).")
    }
    # the program changed: the graphics cache may need a rebuild
    Set-VcConfigValue update_cache_check 'yes'
    $msg = "Version $($best.Version) is ready. The launcher closes now, installs it, and opens again. Your profiles, saves and caches are not touched. Settings > `"Build graphics cache`" is offered afterwards in case the update needs it."
    if ($NoApply) { return @{ Ok = $true; Changed = @(); NeedsBuild = $false; Restart = $false; Message = $msg; Stage = (Join-Path $tmp 'tree'); Tmp = $tmp } }
    $applyCopy = Join-Path $tmp 'update-apply.ps1'
    Copy-Item (Join-Path $PSScriptRoot 'update-apply.ps1') $applyCopy -Force
    Start-Process powershell -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$applyCopy`"", '-Stage', "`"$(Join-Path $tmp 'tree')`"", '-Target', "`"$Workspace`"", '-WaitPid', $PID, '-Cleanup', "`"$tmp`"")
    return @{ Ok = $true; Changed = @(); NeedsBuild = $false; Restart = $true; Message = $msg }
}

function Get-VcUpdateStatus([string]$Workspace = '') {
    if (-not $Workspace) { $Workspace = Split-Path -Parent $script:VcProgram }
    $r = [ordered]@{ State = ''; Behind = 0; Ahead = 0; Message = ''; Remote = '' }
    if (-not (Find-VcGit)) { $r.State = 'NoGit'; $r.Message = 'git is not installed, so updates can not be checked (the installer step installs it).'; return [pscustomobject]$r }
    if (-not (Test-Path (Join-Path $Workspace '.git')) -and (Get-VcInstalledVersion $Workspace)) { return (Get-VcReleaseStatus $Workspace) }
    if (-not (Test-Path (Join-Path $Workspace '.git'))) { $r.State = 'NotARepo'; $r.Message = 'This copy was not made from the repository (no .git), so there is nothing to update from. Use the installer to get a fresh copy.'; return [pscustomobject]$r }
    $u = Invoke-VcGit $Workspace @('remote', 'get-url', 'origin') 8000
    if ($u.Exit -ne 0 -or -not $u.Out) { $r.State = 'NoRemote'; $r.Message = 'The repository has no "origin" address, so updates can not be checked.'; return [pscustomobject]$r }
    $r.Remote = $u.Out.Trim()
    $f = Invoke-VcGit $Workspace @('fetch', '--quiet', 'origin') 30000
    if ($f.Exit -ne 0) {
        if ($f.Out -match 'Authentication failed|could not read Username|terminal prompts disabled|Invalid username or password|Repository not found|returned error: 40[134]|Permission denied') {
            $r.State = 'NoAccess'; $r.Message = 'Could not check: this PC is not signed in to GitHub (or the account has no access to the repository). Sign in once (Git Credential Manager: run  git credential-manager github login  in a terminal, or push once from a Git GUI), then check again.'
        } else { $r.State = 'Offline'; $r.Message = 'Could not reach the repository (no internet, or it is not available): updates were not checked.' }
        return [pscustomobject]$r
    }
    $c = Invoke-VcGit $Workspace @('rev-list', '--left-right', '--count', 'HEAD...@{u}') 10000
    if ($c.Exit -ne 0 -or $c.Out -notmatch '^(\d+)\s+(\d+)') { $r.State = 'NoRemote'; $r.Message = 'The branch is not linked to a branch in the repository, so updates can not be compared.'; return [pscustomobject]$r }
    $r.Ahead = [int]$Matches[1]; $r.Behind = [int]$Matches[2]
    if ($r.Behind -gt 0) { $r.State = 'Behind'; $r.Message = "An update is available ($($r.Behind) new change$(if ($r.Behind -ne 1) { 's' }))." }
    elseif ($r.Ahead -gt 0) { $r.State = 'Ahead'; $r.Message = 'You are up to date (this copy also has changes of its own).' }
    else { $r.State = 'UpToDate'; $r.Message = 'You have the newest version.' }
    return [pscustomobject]$r
}

function Set-VcUpdateFlags([string[]]$ChangedFiles) {
    $needsBuild = [bool]@($ChangedFiles | Where-Object { $_ -match '^Runtime/source/(apps|crates|shaders|locales)/|^Runtime/source/Cargo\.(toml|lock)$|^Runtime/source/rust-toolchain\.toml$' }).Count
    Set-VcConfigValue update_cache_check 'yes'
    if ($needsBuild) { Set-VcConfigValue update_needs_build 'yes' }
    return $needsBuild
}

function Install-VcUpdate([string]$Workspace = '') {
    if (-not $Workspace) { $Workspace = Split-Path -Parent $script:VcProgram }
    if (-not (Test-Path (Join-Path $Workspace '.git')) -and (Get-VcInstalledVersion $Workspace)) { return (Install-VcReleaseUpdate $Workspace) }
    $before = Invoke-VcGit $Workspace @('rev-parse', 'HEAD') 8000
    $p = Invoke-VcGit $Workspace @('pull', '--ff-only', '--quiet') 120000
    if ($p.Exit -ne 0) {
        $why = if ($p.TimedOut) { 'it took too long' } elseif ($p.Out -match 'overwritten|local changes|Your local changes') { 'files of this copy were changed by hand and would be overwritten' } elseif ($p.Out -match 'Not possible to fast-forward|diverge') { 'this copy has changes of its own that the repository does not have' } else { $p.Out }
        return @{ Ok = $false; Changed = @(); NeedsBuild = $false; Message = "The update was not installed: $why" }
    }
    $after = Invoke-VcGit $Workspace @('rev-parse', 'HEAD') 8000
    if ($before.Out -eq $after.Out) { return @{ Ok = $true; Changed = @(); NeedsBuild = $false; Message = 'Already up to date.' } }
    $d = Invoke-VcGit $Workspace @('diff', '--name-only', $before.Out, $after.Out) 20000
    $changed = @($d.Out -split "`r?`n" | Where-Object { $_ })
    $nb = Set-VcUpdateFlags $changed
    $msg = "Updated: $($changed.Count) file(s) changed."
    if ($nb) { $msg += ' The program code changed: open Settings > "Install and build the program" once.' }
    $msg += ' Settings > "Build graphics cache" is now offered in case the update needs it.'
    return @{ Ok = $true; Changed = $changed; NeedsBuild = $nb; Message = $msg }
}
