# check-git-login.ps1: is a GitHub account signed in on THIS PC (Git Credential Manager)? It never opens a login window, never waits,
# and never prints the token.
#   check-git-login.ps1                    checks the account TobyToadLive
#   check-git-login.ps1 -User <name>       another account
# Exit code 0 = signed in. Exit code 2 = NOT signed in: the AI must STOP and ASK THE USER to sign in on their own screen (see AGENTS.md section 9).
# Exit code 3 = the check hung (a login window is probably waiting on the user's screen).
param([string]$User = 'TobyToadLive')
$env:GIT_TERMINAL_PROMPT = '0'; $env:GCM_INTERACTIVE = 'never'
$job = Start-Job -ScriptBlock { param($u) $env:GIT_TERMINAL_PROMPT = '0'; $env:GCM_INTERACTIVE = 'never'; ("protocol=https`nhost=github.com`nusername=$u`n`n" | git credential fill 2>$null) } -ArgumentList $User
if (-not (Wait-Job $job -Timeout 25)) {
    Stop-Job $job; Remove-Job $job -Force
    Write-Host 'The login check did not finish in 25 s: a sign-in window is probably open on the USER''s screen. Ask the user to finish or close it, then run this again.'
    exit 3
}
$out = Receive-Job $job; Remove-Job $job -Force
if (@($out | Select-String '^password=.+').Count) { "signed in: a stored GitHub login for '$User' exists on this PC (the token is not shown)"; exit 0 }
Write-Host "NOT signed in to GitHub as '$User' on this PC."
Write-Host 'The AI must not try other ways. ASK THE USER to sign in once on THEIR screen, with any of:'
Write-Host '  - a terminal:  git credential-manager github login   (a browser window opens; sign in as ' + $User + ')'
Write-Host '  - or Git GUI / GitHub Desktop: open the project, press Push once and sign in'
Write-Host 'Then run this check again. Never put a password or token into a script, a command line or a chat.'
exit 2