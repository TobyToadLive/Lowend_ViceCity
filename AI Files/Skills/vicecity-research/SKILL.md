---
name: vicecity-research
description: Use when a ViceCity (Lowend_ViceCity) performance or rendering problem needs outside knowledge - pulling reference repos into GitHub, indexing and saving web pages, searching what is already downloaded, and reading it. Explains AI Files\Tools\pull-repo.ps1, AI Files\Tools\index-site.ps1, the GitHub folder and where Plan.md section 5a points per problem.
---

# ViceCity research: repos and websites

The full, current text of this skill is in `AI Files\MARKDOWNS\AGENTS.md` section 8 (including the morning patch watch, `AI Files\Tools\patch-watch.ps1`). If this file and AGENTS.md differ, AGENTS.md wins.

Workspace: `C:\Program Files (x86)\Personal Projects\Lowend_ViceCity`. Program folder: `Runtime` (start shell calls there).
The reference repos are in `GitHub\Repos\<group>\<name>` (the only thing in `GitHub`). The scripts are in `AI Files\Tools\`; the notes are in `AI Files\Research\`: `Repo lists\` (repos.txt, repo-status.txt, removed.txt, updates.txt), `Patches\`, `Game manifest\`, `Saved web pages\`, `websites.txt`, `Read me first.txt`. Copies of upstream files being ported go to `Runtime\tools\work\converted`. None of it is pushed to git.

1. Look at what exists: `Get-Content "..\..\AI Files\Research\Repo lists\repos.txt"` and `AI Files\Tools\index-site.ps1 -List`.
2. Search it: `AI Files\Tools\index-site.ps1 -Find <word>` (index + saved pages), and the `grep` tool with `path` = `GitHub\Repos\<repo>`.
   The upstream copy (`larpcity-upstream`) still uses `larp-*` crate names.
3. Not found: `websearch`, then `webfetch` the best page. Save it: `AI Files\Tools\index-site.ps1 -Add <url> -Note "why" -Save`.
4. A whole project is useful: `AI Files\Tools\pull-repo.ps1 -Url <git url> -Group "<Group>" -Why "what to learn"` (shallow clone into `GitHub\Repos\<group>\<name>`; groups: LarpCity, Translators and Emulators, D3D12 Reference, Game Tools, Other). Refresh: `-Update <name>`.
5. Before using upstream code: copy it out of GitHub, run `tools\rename-upstream-files.ps1 -Path <copy>`, check the repo's LICENSE.
6. Write the verdict (file, idea, won/lost/blocked, numbers) into Plan.md section 5a and, if it changed a decision, LOG.md (`tools\add-log-entry.ps1 -Add`).

Plan.md section 5a lists, per problem (P0 shader optimiser, P1 gaps between lists, P2 barriers, P3 async compute, P4 uploads and memory,
P5 untranslatable shaders, P6 CPU, P7 upstream), the exact files and pages to read first.
