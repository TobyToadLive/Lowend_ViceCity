# push-project.ps1: pushes the PROJECT (code, scripts, README, rules) to GitHub  https://github.com/TobyToadLive/Lowend_ViceCity
#   push-project.ps1 -Push "what improved, with the number"   commit everything that is not ignored and push to main
#                                                              (only for a CLEAR improvement, see Plan.md section 3)
#   push-project.ps1 -Check                                    run every guard, commit and push nothing
#   push-project.ps1 -Fresh "message"                          CLEAN SLATE: replace the whole history on GitHub with one new commit
#                                                              (force push, same guards). Only when the user asks for it.
#   push-project.ps1 -Upstream                                 fetch the LarpCity upstream, list its newest commits
# The git repository is the whole workspace (<root> = ...\Lowend_ViceCity). What is NOT tracked is defined in ONE place,
# AI Files\Tools\ignore-rules.txt (there is no .gitignore and no .gitkeep anywhere); AI Files\Tools\empty-folders.txt lists the empty
# folders every PC needs (this script and launcher\setup.ps1 create them). Never pushed: .md files, AI Files, Game, GitHub (except
# Tools), test contents, Caches, Data, bin, logs, AI-tool folders, chat logs, binaries, recordings.
# The AI Files folder is NOT in this repo until the final GitHub step (it had its own repo MD-Game, deleted 12 Dec 2026); see Plan.md 1a item 14.
# The repo shows: Game (one text file), README FILES (the readmes), Runtime, Tests (one text file), README.txt (a pointer), ViceCity.exe. GitHub\ and AI Files\ are local folders and are not in it.
# GitHub login: Git Credential Manager already holds the TobyToadLive login. This script reads it and sends it as a one-off
# header, so the "Select an account" window never appears and nothing is stored. The token is never printed.
param([string]$Push = '', [string]$Fresh = '', [switch]$Upstream, [switch]$Check)
$env:GIT_TERMINAL_PROMPT = '0'; $env:GCM_INTERACTIVE = 'never'      # git never opens a login window or waits for one (check-git-login.ps1 tells the AI to ask the user to sign in)
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)          # the git root: the whole workspace
$p = 'Runtime'                                 # the program folder, as git writes it
Set-Location $root
# the ignore rules live in the repository, git is pointed at them (absolute path: git resolves it from where it runs)
git config core.excludesFile (Join-Path $root 'AI Files\Tools\ignore-rules.txt').Replace('\', '/')
foreach ($line in Get-Content (Join-Path $root 'AI Files\Tools\empty-folders.txt')) {
    if ($line.Trim() -and -not $line.StartsWith('#')) { New-Item -ItemType Directory -Force (Join-Path $root $line.Trim()) | Out-Null }
}
if ($Upstream) {
    git fetch upstream 2>&1 | Out-Null
    git log upstream/main -15 --format='%h %ad %s' --date=short
    'Compare files with: git diff HEAD upstream/main --stat -- <path>   (histories are unrelated: do not merge, port by file)'
    return
}
if (-not $Push -and -not $Fresh -and -not $Check) { throw 'give -Push "message", -Fresh "message", -Check or -Upstream' }
$cred = ("protocol=https`nhost=github.com`nusername=TobyToadLive`n`n" | git credential fill 2>$null)
$tok = ($cred | Select-String '^password=(.*)$').Matches[0].Groups[1].Value
if (-not $tok) { throw 'no stored GitHub login for TobyToadLive: see Plan.md section 4a' }
$b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("TobyToadLive:$tok"))
git add -A 2>&1 | Where-Object { $_ -notmatch 'LF will be replaced' }
foreach ($x in (git ls-files -ci --exclude-standard)) { git rm -q --cached -- $x }      # tracked but now ignored
$stagedAll = @(git diff --cached --name-only)                         # everything that changes, deletions included
$staged = @(git diff --cached --name-only --diff-filter=d)             # what is ADDED or CHANGED: the guards look at these (a deletion of a forbidden file is fine)

# ---- guard 1: nothing that must stay on this PC
$shipAi = '^AI Files/(MARKDOWNS/(Plan|AGENTS|LOG)\.md$|MCP/[^/]+\.json$|Skills/[^/]+/SKILL\.md$|Skills/[^/]+/[^/]+\.(txt|ps1|json)$|Tools/[^/]+$|Research/(Repo lists/[^/]+|websites\.txt|Read me first\.txt)$)'   # what ships from AI Files (user, 13 Dec 2026)
$aiShipping = @($staged | Where-Object { $_ -match $shipAi })
$staged = @($staged | Where-Object { $_ -notmatch $shipAi })      # the rules below are for everything else; the shipped AI Files paths are checked on their own
$bad = @($staged | Select-String -CaseSensitive:$false '\.(exe|dll|pdb|zip|mkv|ttpf|md|mdx|markdown)$|(^|/)\.(kilo|claude|agents|opencode|cursor|aider|continue|windsurf|codex)|(^|/)(CLAUDE|AGENTS|GEMINI)|chat|transcript|conversation')
$bad += @($staged | Select-String -CaseSensitive '^Game/(?!START HERE\.txt$)|^AI Files/|^GitHub/|^Tests/(?!About the test folders\.txt$)|^Runtime/(Caches|Data|bin|logs|Icons|source/target)/')
$bad = @($bad | Where-Object { "$_" -ne 'ViceCity.exe' })      # the launcher exe is the one binary that belongs in the repo
$bad += @($staged | Select-String -CaseSensitive '(^|/)(\.gitignore|\.gitattributes|\.gitkeep)$|(^|/)\.github/(?!workflows/mac-pkg\.yml$)')   # git files live in AI Files\Tools (the one workflow that builds the Mac installer is allowed)
if ($bad.Count) { git reset -q; throw "refusing to push binaries, game files, .md files, AI-tool folders, chat logs, stray git files, or anything inside Game/AI Files/GitHub/Tests/Caches/Data/bin: $($bad -join ', ')" }

# ---- guard 1b: what ships from AI Files: only the allow-listed paths, and no secret, profile path or e-mail address in them
$aiBad = @($stagedAll | Where-Object { $_ -match '^AI Files/' -and $_ -notmatch $shipAi })
if ($aiBad.Count) { git reset -q; throw "refusing: these AI Files paths do not ship: $($aiBad -join ', ')" }
if (Test-Path 'AI Files/.git') { git reset -q; throw 'refusing: AI Files\.git exists (a nested repository): remove it first (Plan.md 1a item 14)' }
foreach ($x in $aiShipping) {
    if (-not (Test-Path -LiteralPath $x)) { continue }
    $text = Get-Content -LiteralPath $x -Raw -ErrorAction SilentlyContinue
    if ($text -match 'gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|sk-[A-Za-z0-9_\-]{30,}|Authorization:\s*(Basic|Bearer)\s+[A-Za-z0-9+/=._\-]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----') { git reset -q; throw "refusing: a secret-looking string in $x" }
    if ($text -match '[A-Za-z]:\\Users\\(?!Public\\|Default\\|%|<|username|YourName)[^\\\s]+\\' -or $text -match '[\w.+-]+@(gmail|outlook|hotmail|yahoo|proton)\.[a-z]+') { git reset -q; throw "refusing: a profile path or e-mail address in $x" }
}

# ---- guard 2: structure: a push must leave a repository someone else can clone and set up
$problems = New-Object System.Collections.Generic.List[string]
foreach ($need in 'README.txt', 'LICENSE', 'README FILES/README - Players.txt', 'README FILES/README - Developers.txt', 'README FILES/Credits.txt', 'ViceCity.exe', 'Game/START HERE.txt', 'Tests/About the test folders.txt',
    "$p/launcher/setup.ps1", "$p/launcher/play.ps1", "$p/launcher/start-game.ps1", "$p/launcher/check-game.ps1", "$p/launcher/vc-config.ps1",
    "$p/source/Cargo.toml", "$p/source/rust-toolchain.toml", "$p/source/LICENSE", "$p/source/apps", "$p/source/crates", "$p/source/shaders", "$p/source/locales", "$p/presets",
    "$p/config/game-layout.txt", "$p/tools/add-log-entry.ps1") {
    if (-not (Test-Path $need)) { $problems.Add("missing from the tree: $need") }
}
$readmes = @(git ls-files --cached --others --exclude-standard | Where-Object { $_ -notlike 'README FILES/*' } | Select-String -CaseSensitive:$false 'readme')
if ($readmes.Count -ne 1) { $problems.Add("$($readmes.Count) READMEs ($($readmes -join ', ')): exactly one README.txt, at the root, as a pointer; the other readmes are in README FILES/") }
$deleted = @(git diff --cached --name-status | Select-String '^D')
if ($deleted.Count -gt 25 -and -not $env:ALLOW_BIG_DELETE) { $problems.Add("$($deleted.Count) files deleted in one push: set ALLOW_BIG_DELETE=1 if intended") }
$mine = git ls-files --cached | Select-String "^(README\.txt|README FILES/|$p/launcher/)"
foreach ($m in $mine) { if (Select-String -Path $m -Pattern 'C:\\Users\\' -Quiet) { $problems.Add("machine-specific path in $m") } }
if (Test-Path "$p/.git") { $problems.Add("a nested .git folder in $p would turn it into a submodule") }
cargo metadata --no-deps --format-version 1 --manifest-path "$p/source/Cargo.toml" *> $null
if ($LASTEXITCODE -ne 0) { $problems.Add('cargo metadata fails: a Cargo.toml is broken') }
if ($problems.Count) { git reset -q; throw ("push refused:`n  " + ($problems -join "`n  ")) }

# ---- guard 3: the test gate (the TEST step of the loop, enforced here): when program code changed, all workspace tests must pass
# first. Skipped only with SKIP_TEST_GATE=1 (docs/scripts-only pushes never trigger it).
$codeChanged = @($staged | Select-String "^$p/source/(apps|crates|shaders)/|^$p/source/Cargo\.(toml|lock)$")
if ($codeChanged.Count -and -not $env:SKIP_TEST_GATE -and -not $Check) {
    Write-Host "test gate: $($codeChanged.Count) program files changed, running cargo test --workspace ..."
    # From Runtime\source (the Rust workspace): its .cargo\config.toml and rust-toolchain.toml (the MSVC target) apply only there.
    Push-Location "$p/source"
    cargo test --workspace --quiet *> $null
    $testExit = $LASTEXITCODE
    Pop-Location
    if ($testExit -ne 0) { git reset -q; throw 'push refused: cargo test --workspace fails (fix it, push again)' }
    Write-Host 'test gate: passed'
}
# launcher gate: the launcher scripts have their own tests (launcher, wizard, recording); they must pass when those scripts changed
$launcherChanged = @($staged | Select-String "^$p/(launcher|tools|presets|config)/")
if ($launcherChanged.Count -and -not $env:SKIP_TEST_GATE -and -not $Check) {
    Write-Host "launcher gate: $($launcherChanged.Count) launcher/tool files changed, running the launcher tests ..."
    foreach ($tc in @(@('tools/test-launcher.ps1'), @('tools/test-record.ps1', '-NoCapture'), @('tools/test-update.ps1'), @('tools/test-advanced.ps1'), @('tools/test-saves.ps1'), @('launcher/wizard.ps1', '-SelfTest'))) {
        $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $p $tc[0]) @($tc | Select-Object -Skip 1) 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { git reset -q; throw "push refused: $($tc[0]) fails:`n$($out.Substring([Math]::Max(0, $out.Length - 600)))" }
    }
    Write-Host 'launcher gate: passed'
}
if ($Check) { "guards passed: $($stagedAll.Count) change(s) would be pushed ($($deleted.Count) deletions)"; git reset -q; return }
if ($Fresh) {
    git checkout -q --orphan fresh-slate
    git rm -r -q --cached . 2>&1 | Out-Null
    git add -A 2>&1 | Where-Object { $_ -notmatch 'LF will be replaced' }
    foreach ($x in (git ls-files -ci --exclude-standard)) { git rm -q --cached -- $x }
    git -c core.safecrlf=false commit -q -m $Fresh
    git branch -M main
    git -c "http.extraheader=Authorization: Basic $b64" push --force origin main 2>&1 | Select-Object -Last 3
    git log --oneline -3
    return
}
if ($stagedAll.Count) { git -c core.safecrlf=false commit -q -m $Push }
git -c "http.extraheader=Authorization: Basic $b64" push origin main 2>&1 | Select-Object -Last 3
git log --oneline -3
