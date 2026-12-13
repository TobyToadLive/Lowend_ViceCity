# add-log-entry.ps1: the project's continuous run log, <root>\AI Files\MARKDOWNS\LOG.md.
#   tools\add-log-entry.ps1 -Add "what changed, evidence, result"     append one dated entry at the END (oldest first)
#   tools\add-log-entry.ps1 -Check                                    size and room left
# The log is continuous: entries are only ever appended. It clears itself only when adding an entry
# would take it past 200,000 characters: the old log is first copied to tools\work\archive\LOG-<date>.txt
# (outside MARKDOWNS, which may hold only .md files), then LOG.md starts again with its header.
param([string]$Add = '', [switch]$Check)
$limit = 200000
$repo = Split-Path -Parent $PSScriptRoot
$md = Join-Path (Split-Path -Parent $repo) 'AI Files\MARKDOWNS'
$file = Join-Path $md 'LOG.md'
$header = @'
# AGT 6 - Run log

Continuous log, OLDEST FIRST: entries are only appended at the end (tools\add-log-entry.ps1 -Add "..."), never edited or
reordered. When it would pass 200,000 characters it clears itself (the old text is kept in
tools\work\archive\LOG-<date>.txt). One short entry per loop pass: what changed, evidence, result.
Goal, status and next steps live in Plan.md; the operating manual (tools, layout, rules) in AGENTS.md.

'@
if (-not (Test-Path $md)) { throw "no MARKDOWNS folder at $md" }
if (-not (Test-Path $file)) { [IO.File]::WriteAllText($file, $header) }
$text = [IO.File]::ReadAllText($file)
if ($Check -or -not $Add) { '{0:N0} of {1:N0} characters used, {2:N0} left' -f $text.Length, $limit, ($limit - $text.Length); return }
$entry = "`n## $(Get-Date -Format 'yyyy-MM-dd HH:mm')`n$($Add.Trim())`n"
if ($text.Length + $entry.Length -gt $limit) {
    $archive = Join-Path $PSScriptRoot 'work\archive'
    New-Item -ItemType Directory -Force $archive | Out-Null
    $copy = Join-Path $archive ("LOG-{0}.txt" -f (Get-Date -Format 'yyyy-MM-dd_HHmm'))
    [IO.File]::WriteAllText($copy, $text)
    $text = $header + "`n(The previous log passed $limit characters and was archived to tools\work\archive\$(Split-Path -Leaf $copy).)`n"
    "log cleared after $limit characters; old log archived to $copy"
}
[IO.File]::WriteAllText($file, $text + $entry)
'added; {0:N0} of {1:N0} characters used' -f ($text.Length + $entry.Length), $limit
