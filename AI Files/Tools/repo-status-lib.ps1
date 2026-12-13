# repo-status-lib.ps1: the MIGRATION LEDGER of the pulled repositories (AI Files\Research\Repo lists\repo-status.txt). Dot-source it:
#   . "$PSScriptRoot\repo-status-lib.ps1"
# One tab-separated line per repo:  name <TAB> status <TAB> taken <TAB> left <TAB> updated
# Statuses:
#   pending     pulled, not read yet (watched every morning)
#   reference   read; useful ideas were taken or may be taken later (watched every morning)
#   used-up     everything useful has been migrated into the pipeline: ELIGIBLE FOR REMOVAL
#   dropped     read and judged not useful (or a duplicate of another repo): ELIGIBLE FOR REMOVAL
#   removed     deleted from disk (the line stays as the record)
# Only pending and reference repos are watched (patch-watch.ps1, pull-repo.ps1 -UpdateAll): a repo nobody needs must not keep growing.
# Nothing is deleted without the status being used-up or dropped, the user's confirmation, and (for a repo with no remote) -Force.

function Get-VcRepoLedgerPath { Join-Path (Split-Path -Parent $PSScriptRoot) 'Research\Repo lists\repo-status.txt' }

function Read-VcRepoLedger {
    $path = Get-VcRepoLedgerPath
    $map = [ordered]@{}
    if (Test-Path $path) {
        foreach ($line in (Get-Content $path | Select-Object -Skip 1)) {
            $f = $line -split "`t"
            if ($f.Count -ge 2 -and $f[0]) { $map[$f[0]] = [pscustomobject]@{ Name = $f[0]; Status = $f[1]; Taken = $(if ($f.Count -gt 2) { $f[2] } else { '' }); Left = $(if ($f.Count -gt 3) { $f[3] } else { '' }); Updated = $(if ($f.Count -gt 4) { $f[4] } else { '' }) } }
        }
    }
    return $map
}

function Write-VcRepoLedger($Map) {
    $path = Get-VcRepoLedgerPath
    $lines = @("name`tstatus`ttaken`tleft`tupdated")
    foreach ($e in $Map.Values) { $lines += ("{0}`t{1}`t{2}`t{3}`t{4}" -f $e.Name, $e.Status, ($e.Taken -replace "[`t`r`n]", ' '), ($e.Left -replace "[`t`r`n]", ' '), $e.Updated) }
    $lines | Set-Content $path -Encoding UTF8
}

# The status of a repo; a repo with no line is 'pending'.
function Get-VcRepoStatus([string]$Name) {
    $map = Read-VcRepoLedger
    if ($map.Contains($Name)) { return $map[$Name].Status }
    return 'pending'
}

# Is this repo watched (fetched for new patches)?
function Test-VcRepoWatched([string]$Name) { (Get-VcRepoStatus $Name) -in 'pending', 'reference' }

function Set-VcRepoStatus([string]$Name, [string]$State, [string]$Taken = $null, [string]$Left = $null) {
    if ($State -notin 'pending', 'reference', 'used-up', 'dropped', 'removed') { throw "status is pending, reference, used-up, dropped or removed, not '$State'" }
    $map = Read-VcRepoLedger
    $old = if ($map.Contains($Name)) { $map[$Name] } else { [pscustomobject]@{ Name = $Name; Status = 'pending'; Taken = ''; Left = ''; Updated = '' } }
    $map[$Name] = [pscustomobject]@{
        Name = $Name; Status = $State
        Taken = $(if ($null -ne $Taken) { $Taken } else { $old.Taken }); Left = $(if ($null -ne $Left) { $Left } else { $old.Left })
        Updated = (Get-Date -Format 'yyyy-MM-dd')
    }
    Write-VcRepoLedger $map
}

# The folder of a repo from repos.txt (name, group), or $null.
function Get-VcRepoDir([string]$Name) {
    $root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $index = Join-Path (Split-Path -Parent $PSScriptRoot) 'Research\Repo lists\repos.txt'
    foreach ($line in (Get-Content $index | Select-Object -Skip 1)) {
        $f = $line -split "`t"
        if ($f[1] -eq $Name) { return (Join-Path $root "GitHub\Repos\$($f[2])\$Name") }
    }
    return $null
}
