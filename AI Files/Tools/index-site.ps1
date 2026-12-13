# index-site.ps1: keep the index of web pages worth knowing (docs, blog posts, release pages, wikis) in
# <root>\AI Files\Research\websites.txt, optionally saving a page's text next to it so it can be searched offline.
#   AI Files\Tools\index-site.ps1 -Add https://gpuopen.com/... -Note "RDNA performance tips" [-Save]
#   AI Files\Tools\index-site.ps1 -List                     the whole index
#   AI Files\Tools\index-site.ps1 -Find barrier             index lines and saved pages that mention the word
#   AI Files\Tools\index-site.ps1 -Check                    which indexed URLs answer right now
# Index line (tab separated): date, url, status (ok/failed/unchecked), saved file or "-", note.
# Saved pages: AI Files\Research\Saved web pages\<slug>.txt (plain text). Nothing here is pushed to git.
param([string]$Add = '', [string]$Note = '', [switch]$Save, [switch]$List, [string]$Find = '', [switch]$Check)
$ErrorActionPreference = 'Stop'
$env:GIT_TERMINAL_PROMPT = '0'; $env:GCM_INTERACTIVE = 'never'      # git never opens a login window or waits for one (check-git-login.ps1 tells the AI to ask the user to sign in)
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$dir = Join-Path $root 'AI Files'
$index = Join-Path $dir 'Research\websites.txt'
$pages = Join-Path $dir 'Research\Saved web pages'
New-Item -ItemType Directory -Force -Path $dir, $pages | Out-Null
if (-not (Test-Path $index)) { "date`turl`tstatus`tsaved`tnote" | Set-Content $index -Encoding UTF8 }
function Fetch([string]$u) {
    try { return Invoke-WebRequest -Uri $u -UseBasicParsing -TimeoutSec 30 -UserAgent 'Mozilla/5.0' } catch { return $null }
}
function Plain([string]$html) {
    $t = $html -replace '(?s)<(script|style)[^>]*>.*?</\1>', ' ' -replace '<[^>]+>', ' '
    ([Net.WebUtility]::HtmlDecode($t) -replace '[ \t]+', ' ' -replace '(\s*\r?\n\s*)+', "`n").Trim()
}
if ($List) { Get-Content $index; return }
if ($Find) {
    Select-String -Path $index -Pattern $Find -SimpleMatch | ForEach-Object { "index: " + $_.Line }
    Select-String -Path (Join-Path $pages '*.txt') -Pattern $Find -SimpleMatch -EA SilentlyContinue | Select-Object -First 30 | ForEach-Object { "$($_.Path | Split-Path -Leaf):$($_.LineNumber): $($_.Line.Trim())" }
    return
}
if ($Check) {
    $rows = @(Get-Content $index | Select-Object -Skip 1 | ForEach-Object { $_ -split "`t" })
    $out = @((Get-Content $index | Select-Object -First 1))
    foreach ($line in (Get-Content $index | Select-Object -Skip 1)) {
        $f = $line -split "`t"
        $r = Fetch $f[1]
        $f[2] = if ($r) { 'ok' } else { 'failed' }
        $out += ($f -join "`t")
        "{0,-7} {1}" -f $f[2], $f[1]
    }
    $out | Set-Content $index -Encoding UTF8
    return
}
if (-not $Add) { throw 'give -Add <url>, -List, -Find <word> or -Check' }
$saved = '-'
$status = 'unchecked'
if ($Save) {
    $r = Fetch $Add
    if ($r) {
        $slug = (($Add -replace '^https?://', '') -replace '[^A-Za-z0-9]+', '-').Trim('-')
        if ($slug.Length -gt 90) { $slug = $slug.Substring(0, 90) }
        $saved = "$slug.txt"
        Plain $r.Content | Set-Content (Join-Path $pages $saved) -Encoding UTF8
        $status = 'ok'
    } else { $status = 'failed' }
}
$kept = @(Get-Content $index | Where-Object { ($_ -split "`t")[1] -ne $Add })
$kept + ("{0}`t{1}`t{2}`t{3}`t{4}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $Add, $status, $saved, $Note) | Set-Content $index -Encoding UTF8
"indexed $Add ($status$(if ($saved -ne '-') { ", saved as Saved web pages\$saved" }))"
