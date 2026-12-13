# check-mds.ps1: the guard that keeps Plan.md, AGENTS.md and LOG.md universal (readable by any AI and by the end user, on any PC).
# Run it after every edit of those files, and before the .md files go into a commit. Prints PASS/FAIL lines; exit code 0 = all passed.
#   powershell -File tools\check-mds.ps1
# Rules:
#   1. no personal absolute path: `C:\Users\<name>\` anywhere; the author's workspace path only on the lines that DEFINE <ROOT>
#   2. no secret: GitHub tokens (gh?_..., github_pat_...), sk-... keys, "Authorization: Bearer ..."
#   3. code fences (lines starting with three backticks) are balanced in every file
#   4. required parts exist: AGENTS.md "## Conventions" and "## 0.", Plan.md "## 10. HANDOFF PROMPT" and "STEP 0", LOG.md has entries
#   5. the handoff prompt is self-contained: it defines <ROOT> and names the three files
#   6. no .md file outside AI Files\MARKDOWNS and AI Files\Skills (GitHub\Repos, target, .git, tools\work are other people's or generated)
$ErrorActionPreference = 'Stop'
$program = Split-Path -Parent $PSScriptRoot
$root = Split-Path -Parent $program
$dir = Join-Path $root 'AI Files\MARKDOWNS'
$fail = 0
function Check([string]$what, [bool]$ok, [string]$detail = '') { if ($ok) { "PASS  $what" } else { "FAIL  $what $detail"; $script:fail++ } }
$fence = [string]([char]96) * 3
$authorRoot = 'C:\Program Files (x86)\Personal Projects\Lowend_ViceCity'

foreach ($name in 'Plan.md', 'AGENTS.md', 'LOG.md') {
    $path = Join-Path $dir $name
    if (-not (Test-Path $path)) { Check "$name exists" $false; continue }
    $lines = [IO.File]::ReadAllText($path) -split "`r?`n"
    $bad = @(); $n = 0
    foreach ($l in $lines) { $n++; if ($l -match 'C:\\Users\\[A-Za-z0-9_.\-]+\\') { $bad += $n } }
    Check "${name}: no personal C:\Users\<name>\ path" ($bad.Count -eq 0) "(lines $($bad -join ','))"
    $bad = @(); $n = 0
    foreach ($l in $lines) { $n++; if ($l.Contains($authorRoot) -and $l -notmatch "author's PC|On the author|defines <ROOT>") { $bad += $n } }
    Check "${name}: the author's workspace path only where <ROOT> is defined" ($bad.Count -eq 0) "(lines $($bad -join ','))"
    $secret = $lines | Where-Object { $_ -match 'gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|sk-[A-Za-z0-9_\-]{30,}|Authorization:\s*(Basic|Bearer)\s+[A-Za-z0-9+/=._\-]{20,}' }
    Check "${name}: no secret" (-not $secret)
    $fences = @($lines | Where-Object { $_.StartsWith($fence) }).Count
    Check "${name}: code fences balanced ($fences)" (($fences % 2) -eq 0)
}
$agents = [IO.File]::ReadAllText((Join-Path $dir 'AGENTS.md'))
$plan = [IO.File]::ReadAllText((Join-Path $dir 'Plan.md'))
$log = [IO.File]::ReadAllText((Join-Path $dir 'LOG.md'))
Check 'AGENTS.md has "## Conventions"' ($agents -match '(?m)^## Conventions')
Check 'AGENTS.md has "## 0."' ($agents -match '(?m)^## 0\. ')
Check 'Plan.md has the handoff prompt section' ($plan -match '(?m)^## 10\. HANDOFF PROMPT')
Check 'Plan.md handoff has STEP 0' ($plan.Contains('STEP 0'))
Check 'LOG.md has entries' ($log.Length -gt 1000)
$i = $plan.IndexOf('## 10. HANDOFF PROMPT')
$prompt = if ($i -ge 0) { $plan.Substring($i) } else { '' }
Check 'handoff prompt defines <ROOT>' ($prompt.Contains('<ROOT> = the workspace root'))
Check 'handoff prompt names AGENTS.md, Plan.md and LOG.md' ($prompt.Contains('AGENTS.md') -and $prompt.Contains('Plan.md') -and $prompt.Contains('LOG.md'))

$stray = Get-ChildItem $root -Recurse -Filter '*.md' -File -Force -ErrorAction SilentlyContinue | Where-Object {
    $f = $_.FullName
    $f -notlike (Join-Path $root 'AI Files\MARKDOWNS\*') -and $f -notlike (Join-Path $root 'AI Files\Skills\*') -and
    $f -notlike (Join-Path $root 'GitHub\Repos\*') -and $f -notlike (Join-Path $root 'GitHub\Releases\*') -and $f -notlike (Join-Path $root 'AI Files\Research\Patches\*') -and
    $f -notmatch '\\(target|\.git|node_modules)\\' -and $f -notlike (Join-Path $program 'tools\work\*')
}
Check 'no .md file outside AI Files\MARKDOWNS and AI Files\Skills' (-not $stray) ("(" + (($stray | Select-Object -First 3 | ForEach-Object { $_.FullName.Substring($root.Length + 1) }) -join '; ') + ")")
# 7. the readmes: README FILES holds the players', developers' and credits files; the root has ONE short pointer README.txt (GitHub shows only that one)
$rf = Join-Path $root 'README FILES'
foreach ($n in 'README - Players.txt', 'README - Developers.txt', 'Credits.txt') { Check "README FILES\$n exists" (Test-Path (Join-Path $rf $n)) }
$rootReadme = Join-Path $root 'README.txt'
Check 'root README.txt exists and is a short pointer (under 40 lines)' ((Test-Path $rootReadme) -and @(Get-Content $rootReadme).Count -lt 40)
$otherReadmes = @(Get-ChildItem $root -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)^readme' -and $_.FullName -notlike (Join-Path $root 'README FILES\*') -and $_.FullName -ne $rootReadme -and $_.FullName -notlike (Join-Path $root 'GitHub\Repos\*') -and $_.FullName -notlike (Join-Path $root 'GitHub\Releases\*') -and $_.FullName -notlike (Join-Path $root 'AI Files\*') -and $_.FullName -notmatch '\\(target|\.git|node_modules|work)\\' })
Check 'no other readme file in the project (all readmes are in README FILES)' (-not $otherReadmes) ("(" + (($otherReadmes | Select-Object -First 3 | ForEach-Object { $_.FullName.Substring($root.Length + 1) }) -join '; ') + ")")

# 8. what ships from AI Files: the ignore rules keep the personal and third-party parts out (they must change together with push-project.ps1's guards)
$rules = Get-Content (Join-Path $root 'AI Files\Tools\ignore-rules.txt')
foreach ($need in '/AI Files/.git/', '/AI Files/Skills/synced/', '/AI Files/Skills/vicecity-chat-backup/', '/AI Files/Research/Saved web pages/', '/AI Files/Research/Patches/', '/AI Files/Research/Game manifest/', '/AI Files/Tools/backup-ai-files.ps1', '/AI Files/Tools/backup-to-f.ps1', '/GitHub/', '!/AI Files/MARKDOWNS/*.md') {
    Check "ignore-rules.txt has $need" ($rules -contains $need)
}
$lastMd = [array]::LastIndexOf($rules, '!/AI Files/MARKDOWNS/*.md'); $lastRule = ($rules | Where-Object { $_.Trim() -and -not $_.StartsWith('#') }).Count
Check 'the .md allow-list line comes after every *.md rule' ($lastMd -gt [array]::LastIndexOf($rules, 'GEMINI.md'))
Check 'push-project.ps1 scans what ships from AI Files' ((Get-Content (Join-Path $root 'AI Files\Tools\push-project.ps1') -Raw) -match 'guard 1b')
"$fail failure(s)"
exit $(if ($fail) { 1 } else { 0 })
