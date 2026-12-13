# AGENTS.md - ViceCity runtime: operating manual for AI agents

Native Windows runtime for Xbox Series (Scarlett) titles. A Rust workspace whose one binary, `vicecity`,
inspects/converts title data and runs the title's own x86-64 image in-process, translating its Xbox system API
and D3D12.X GPU commands onto host D3D12. Not a general emulator. (Formerly "larp"/"VIctory"; built on the
LarpCity runtime, GPL-3.0-or-later; keep the LICENSE and the LarpCity credit.)

**This file lives in `<ROOT>\AI Files\MARKDOWNS`, next to `Plan.md` (goal, loop, work list, tools) and `LOG.md`
(history). Read `Plan.md` sections 1-5 and the top of `LOG.md` first. All of the project's `.md` files exist ONLY in that folder (skills' `SKILL.md` files live in `AI Files\Skills`, section 0):
never create one anywhere else, never push one to git.**

## Conventions (read once; they apply to Plan.md, AGENTS.md and LOG.md)

- **`<ROOT>`** is the workspace root, the folder that holds `AI Files`, `Game`, `GitHub`, `Runtime`, `Tests` and `ViceCity.exe`. On the author's PC it is `C:\Program Files (x86)\Personal Projects\Lowend_ViceCity`; on yours it is wherever you cloned it. Paths in these files are relative to `<ROOT>` (or start with `%USERPROFILE%`, the user's home folder). The **program folder** is `<ROOT>\Runtime`.
- **Tool names are generic.** Read *shell* as your command tool (PowerShell on Windows), *read / write / edit* as your file tools, *grep / glob* as your search tools, *websearch / webfetch* as your web search and page fetch tools, *skill tool* as a tool that loads a `SKILL.md` (if you have none, open the file and read it), *subagent* as a way to run a parallel helper. Every step in these files can be done with a shell and a file editor alone.
- **These three files are the single source of truth** for any AI and for the end user. Do not keep project knowledge in a tool-private place (chat memory, a hidden notes file). If you learn something, put it in the right file (`Plan.md` goal, loop and work list; `AGENTS.md` how to operate and where things are; `LOG.md` history via `tools\add-log-entry.ps1`). Update them after every finished step, in plain words, so the next AI (a different model, a different tool) can continue without asking. **Their purpose:** the end user's AI programming loop. Keep the open problems and the performance opportunities current, write dense (one fact once), and name the exact tool and command for every step, so any AI follows them without guessing.
- **Editing text by script:** ONE exact string per replacement, and verify (`git -C "AI Files" diff --stat` shows a wrong edit at once; commit a snapshot first). A helper called with a single pair wrapped in `@(@(...))` silently replaces single CHARACTERS across the whole file; it damaged Plan.md, AGENTS.md and scripts twice on 12 Dec 2026 and was undone from a git snapshot. Prefer the edit tool.
- **Check your edit** before you stop: `powershell -File Runtime\tools\check-mds.ps1` (no absolute personal paths outside the definition lines, balanced code fences, the required sections present, no `.md` file outside `AI Files\MARKDOWNS` and `AI Files\Skills`).

## SETUP A: set up a new PC for development (do once; follow in order)

For the AI: do each step, run its CHECK, and go on only when the check passes. Ask the user ONLY at steps marked USER. `<ROOT>` is the folder you cloned into
(the author's PC: `C:\Program Files (x86)\Personal Projects\Lowend_ViceCity`). Every command is PowerShell, started from `<ROOT>` unless it says otherwise.

1. **Windows 10/11, PowerShell 5.1 or newer.** CHECK: `$PSVersionTable.PSVersion` shows 5.1 or higher.
2. **Install the build tools** (asks before each one; add `-Yes` for no questions):
   `powershell -ExecutionPolicy Bypass -File Runtime\launcher\install.ps1`
   By hand, the same four with winget: `winget install -e --id Git.Git`, `winget install -e --id Rustlang.Rustup`,
   `winget install -e --id Microsoft.VisualStudio.2022.BuildTools --override "--quiet --wait --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended"`,
   `winget install -e --id Microsoft.WindowsSDK.10.0.26100` (dxc, the shader compiler). Plus ffmpeg for recordings and frame comparisons: `winget install -e --id Gyan.FFmpeg`.
   CHECK: `git --version`, `cargo --version`, `ffmpeg -version` answer; `Get-ChildItem "C:\Program Files (x86)\Windows Kits\10\bin\*\x64\dxc.exe"` finds a file.
3. **Get the repository** (USER, once: sign in to GitHub on their own screen: `git credential-manager github login`; a private repository needs an account the owner added as a collaborator. A fork works too: change the remote and the account name at the top of `AI Files\Tools\push-project.ps1`):
   `git clone https://github.com/TobyToadLive/Lowend_ViceCity.git "<ROOT>"`.
   CHECK: `powershell -File "AI Files\Tools\check-git-login.ps1"` exits 0. NEVER ask the user for a token or a password, never print one.
4. **Set up the PC and build the program** (USER gives the folder of their own copy of the game, the one with `game_scarlett_master.exe`; the game is never in git):
   `powershell -ExecutionPolicy Bypass -File Runtime\launcher\setup.ps1 -GameDir "<game folder>"`. It makes the folders, writes `Runtime\config\vicecity.ini`, fetches the
   Agility SDK and the signed DLSS / FidelityFX DLLs, builds `Runtime\bin\vicecity.exe` (about 15 minutes, once) and `ViceCity.exe`.
   CHECK: the last line says `READY`.
5. **Skills** (small helpers an AI tool can load; the loop also works without them, because their text is in section 8 below). The one that ships is `vicecity-research`:
   Claude Code: `New-Item -ItemType Junction -Path "$env:USERPROFILE\.claude\skills\vicecity-research" -Target "<ROOT>\AI Files\Skills\vicecity-research"`
   OpenCode: the same into `$env:USERPROFILE\.config\opencode\skills\vicecity-research` (OpenCode also reads `~\.claude\skills`).
   Any other AI tool: do nothing; read section 8.
   CHECK: your tool's skill list shows `vicecity-research`.
6. **MCP servers: none are required.** The loop uses the AI tool's own shell, file read/edit/write, grep/glob and web fetch/search (and, if it has one, a sub-agent for "where is X" questions).
   Only if the tool has NO web fetch: install `uv` (`winget install -e --id astral-sh.uv`) and add the `fetch` server from `AI Files\MCP\mcp.example.json` (Claude Code: `claude mcp add fetch -- uvx mcp-server-fetch`; OpenCode: the `mcp` block of that file into `opencode.json`). Never put a secret in a file under `AI Files`.
7. **Verify the whole setup** (all three must pass before the first change):
   `cd Runtime\source; cargo test --workspace` (26 groups ok) / `powershell -File Runtime\tools\check-mds.ps1` (`0 failure(s)`) / `powershell -File "AI Files\Tools\push-project.ps1" -Check` (`guards passed`).
8. **Start the work.** Give the AI the block in `Plan.md` section 10 (the handoff prompt) as its first message. It starts with the morning check (SETUP B, step M).

## SETUP B: the development loop as a checklist (the full rules are `Plan.md` section 3; tool details are section 6 below)

```
M  morning     ->  1 CODE  ->  2 TEST  ->  3 DEBUG (only if a test failed)  ->  4 RESEARCH (when stuck)  ->  5 UPDATE the three MDs  ->  6 PUSH (only if better)  ->  back to 1
```
- **M. Morning (first thing in a session).** `powershell -File "AI Files\Tools\patch-watch.ps1"` downloads only NEW upstream changes as `.patch` files (never whole repos) and lists them `pending`.
  For each pending patch: read the whole `.patch` and its `.map.txt` (which of OUR files it touches), keep what you learned in LOG.md, then decide:
  `powershell -File "AI Files\Tools\patch-watch.ps1" -Review <repo> -Verdict keep|remove -Note "why"` (keep = useful for our Low/Mid/High and AMD/NVIDIA/Intel/Mac aims: port it in step 1; remove = say why).
- **1. CODE.** Take the top unchecked item of `Plan.md` section 5. Make the smallest change that can win, behind an environment switch or a measurable A/B. Edit with your edit/write tools (never paste code into the chat). `cargo fmt`.
- **2. TEST, in this order, stop at the first failure:** `cd Runtime\source; cargo test -p <crate>`; then `cargo build --release -p vicecity --features "hwrt subrender"`;
  then one game run per card: `powershell -File Runtime\tools\run-test.ps1 -Name <step>` (RTX 3050 = adapter 0) and `... -Gpu 1` (GTX 1650); one game at a time, at most 3 minutes each;
  a run counts only if it prints `memory: commit headroom stayed above 4 GB (clean)`. Read the printed median ms and look at `Tests\AI\Recordings_Photos\<step>\sheet.png`.
  **WIN = the median is lower AND the picture is not worse.** Anything else: undo your edit by hand.
- **3. DEBUG** (only if a test failed or the picture changed): read `Tests\AI\Logs_Notes\<step>.log`, fix, go back to 2. Never leave a broken build in `Runtime\bin\vicecity.exe`; deploy only a tested build (game closed).
- **4. RESEARCH** (before a new item of `Plan.md` section 5a, when two passes in a row did not win, when a crash has no known cause): `index-site.ps1 -Find <word>`, `grep` in `GitHub\Repos`, then web search/fetch,
  then `pull-repo.ps1 -Url <git url> -Group "<group>" -Why "what to learn"` for a whole project. Write the verdict into the row of `Plan.md` 5a. Three failed passes on one item = mark it BLOCKED with the evidence and take the next item.
- **5. UPDATE the three MDs after EVERY finished step, not at the end:** `powershell -File Runtime\tools\add-log-entry.ps1 -Add "what, why, result with numbers"` (LOG.md);
  `Plan.md` for results, decisions and checkboxes; `AGENTS.md` for a changed command, path or rule. Then `powershell -File Runtime\tools\check-mds.ps1` must say `0 failure(s)`.
- **6. PUSH, only for a CLEAR improvement** (faster median or p95, a visible quality gain, a fixed crash or glitch, a new working feature, a finished cleanup). No improvement, a failed experiment, or notes only = do NOT push.
  `powershell -File "AI Files\Tools\push-project.ps1" -Check` first, then `-Push "what improved, with the number"`. The script refuses forbidden content and runs the tests itself when program code changed.
- **Always:** stop only the processes `vicecity`, `vicecity-x`, `vicecity-diag`; never close the user's other programs; never touch the game files; never delete a repository, rewrite history (`-Fresh`) or upload a release without the user's explicit go.
## 0. AI Files: where an agent finds its skills, MCPs, notes and chats (read this first)

Everything an AI agent needs beyond the code lives in `<ROOT>\AI Files`:

| Folder | Holds | Notes |
|---|---|---|
| `AI Files\MARKDOWNS\` | `Plan.md`, `AGENTS.md`, `LOG.md` | the project's documents; the ONLY place for the project's `.md` files |
| `AI Files\Skills\` | every skill (a folder with a `SKILL.md` each): `vicecity-research` (the owner's own chat-backup skill and `synced\`, copies of other tools' skills, stay local and are not in the repository) | the tools still look in `%USERPROFILE%\.claude\skills\`: the entries there are junctions that point INTO `AI Files\Skills`, so edit and add skills in `AI Files\Skills` only (a new skill: make its folder there, then `New-Item -ItemType Junction -Path "$env:USERPROFILE\.claude\skills\<name>" -Target "<its folder>"`) |
| `AI Files\MCP\` | MCP server configs; ships `mcp.example.json` (an OPTIONAL fetch server, see SETUP A step 6) | none are required or configured at the moment (no `mcp` section in `~\.config\opencode\opencode.json*` or `~\.claude.json`; the tools in the harness - automation, classify, image/video generation, opencode - are built into the app, not files). Keep any MCP config or server you add here, and point the tool's config at this folder |
| `AI Files\Tools\` and `AI Files\Research\` | `Tools\` = the git tooling and its tests; `Research\` = the research material (`Repo lists\`, `Patches\`, `Saved web pages\`, `Game manifest\`, `websites.txt`, `Read me first.txt`). `Tools\` holds (`push-project.ps1`, `pull-repo.ps1`, `index-site.ps1`, and the two rule files `ignore-rules.txt` = the ONLY ignore file, `empty-folders.txt`), `Saved web pages\`, and the lists `repos.txt` (name, group, url, commit, why), `websites.txt`, `updates.txt`; `Patches\`, `Game manifest\game-files.txt`, `patches.txt`, `repo-status.txt`; `Read me first.txt` explains it to the user | In the project repo: `Tools\`, `Research\Repo lists\`, `websites.txt` and `Read me first.txt`. LOCAL ONLY: `Patches\`, `Saved web pages\`, `Game manifest\` (see "What goes to which repo"), and the owner's own backup scripts. The reference repos themselves are in `<ROOT>\GitHub\Repos\<group>\<name>` (the only thing in `GitHub\`; the place for ALL new repos, reference only, never edit in place). Checked every morning for NEW upstream patches only by `patch-watch.ps1` (task `ViceCityRepoUpdate`, 09:00, and at the start of every AI session): new changes are saved as `AI Files\Research\Patches\<date>\<repo>.patch` and listed in `patches.txt` as `pending` until an AI has read them and decided keep or remove (section 8 below). NO game files may be in any repo (scan by name+size against `config\game-layout.txt` before and after copying a repo; a repo with game files is not pulled, and the user decides what is deleted). Other groups: LarpCity (larpcity-upstream, larpcity-github-mirror: newer history, has `linux\`), Translators and Emulators (vkd3d-proton, dxvk, xenia-canary), D3D12 Reference (D3D12MemoryAllocator, DirectX-Specs), Game Tools (gta6master-vodka: a trainer, read, never run or inject its binaries) |

On the first prompt: load the skills from `AI Files\Skills` (the skill tool lists them), read the MCP folder for any MCP config,
run `AI Files\Tools\patch-watch.ps1` (morning check) and read `AI Files\Research\Repo lists\repos.txt`, `websites.txt` and `patches.txt` (what research material exists, what is pending), then `MARKDOWNS\Plan.md` (section 5a says where to look for each problem).

**What goes to which repo.** The project repository (`TobyToadLive/Lowend_ViceCity`) holds: `Game\` (one text file, "START HERE: what to do"; the game files and `Game\Caches` stay local), `Runtime\` (the program: code, scripts, config, presets, installers), `Tests\` (one text file), `README FILES\`, `README.txt`, `LICENSE`, `ViceCity.exe` (the launcher, the one binary allowed; it carries the game icon) and `AI Files\` in part: `MARKDOWNS\` (Plan.md, AGENTS.md, LOG.md: the three core MDs), `MCP\` (the optional template), our own `Skills\`, `Tools\` (the git, patch-watch and research scripts) and the lists in `Research\` (`Repo lists\`, `websites.txt`, `Read me first.txt`). NEVER in it: the game files, `GitHub\` (reference clones and the local `Releases\` output), `AI Files\.git`, any real MCP config with a secret, `Skills\synced\` (copies of other tools' skills), `Research\Saved web pages\`, `Research\Patches\`, `Research\Game manifest\`, personal backup scripts, chats, test contents, caches, saves, `bin`, logs, recordings, any other `.md` file (`AI Files\Tools\ignore-rules.txt` excludes them and `AI Files\Tools\push-project.ps1` refuses and unstages a push that would include one, and scans what ships for secrets, profile paths and e-mail addresses; `-Check` rehearses it; `-Fresh "message"` replaces the history with one clean commit). Release files (`ViceCity-Setup`, the portable zip) are built by `Runtime\tools\make-release.ps1`, never committed: they go on the Releases page. The GAME FILES themselves can NOT go to GitHub (208 GB, files up to 71 GB, GitHub refuses files over 100 MB): every user brings their own copy.
There is no `.gitignore`, `.gitattributes`, `.gitkeep` or `.github` anywhere in the project: git is pointed at `AI Files\Tools\ignore-rules.txt` (`git config core.excludesFile`, set by `launcher\setup.ps1` and `push-project.ps1`). Empty folders are created by `launcher\setup.ps1`; `Game` and `Tests` appear in the repo through one readable text file each. The only `.git` folders are the project's own (workspace root), `AI Files\.git` and one inside each pulled repo.
## 1. Where everything is

```
<ROOT>\          = THE GIT REPOSITORY ROOT (origin = github.com/TobyToadLive/Lowend_ViceCity, branch main)
  ViceCity.exe  README.txt        the launcher (built by setup, not in git) and a short pointer README (GitHub front page)
  README FILES\                   ALL readmes: README - Players.txt, README - Developers.txt (layout, AI Files, GitHub login, installing an AI tool, the start-up prompt and loop, tests, push rules), Credits.txt (DRAFT, the owner completes it)
  Game\                           game files (the folder and one text file are in the repo, the files never are; config\vicecity.ini points here)
  Tests\                          AI\{Logs_Notes,Recordings_Photos} = our test output;  User\... = the user's own (do not touch)
  AI Files\                       MARKDOWNS\ (Plan.md LOG.md AGENTS.md)  Skills\  MCP\  Tools\ (scripts + tests)  Research\{Repo lists, Patches, Saved web pages, Game manifest}   (local git history only, no remote; see section 0)
  GitHub\                         Repos\<group>\<name> only (the reference repos)   LOCAL ONLY, not in the project repo (section 0)
  Runtime\   THE PROGRAM FOLDER (only folders at its root, 12 Dec 2026). EVERY cargo command runs in Runtime\source
      source\                   the Rust workspace: apps\vicecity  crates\vicecity-*  shaders\replace  locales\  target\ (build output, not in git)  Cargo.toml  Cargo.lock  rust-toolchain.toml  rustfmt.toml  .cargo\  .vicecity-root  LICENSE
      (rustup and cargo read rust-toolchain.toml and .cargo\ only from the folder they run in and its parents, so they sit WITH Cargo.toml in source\: that is why the whole workspace moved, not single files)
      bin\                      the built program and DLLs only: vicecity.exe, D3D12\, dlss\, fsr\, shader-replace\   (not in git)
      launcher\                 everything a player runs: wizard.ps1 (the window: main screen, gear menu, Profile Editor, setup wizard), play.ps1 (console profile screen), start-game.ps1, check-game.ps1, setup.ps1, install.ps1, set-pagefile.ps1,
                                vc-config.ps1, vc-profiles.ps1, vc-record.ps1 (recording), vc-update.ps1 (update check), vc-advanced.ps1 (Advanced settings from settings.ini), vc-detail.ps1, ViceCity.cs (source of ViceCity.exe)
      config\                   vicecity.ini (this PC: game_dir, game_source, data_root; not in git), game-layout.txt, controls-example.ini
      presets\                  Low.ini  Medium.ini  High.ini
      tools\                    developer scripts: run-test.ps1 send-input.ps1 add-log-entry.ps1 rename-upstream-files.ps1
                                build-launcher-exe.ps1; upstream\ (audio-tests frame-report measure pr-groups descriptor_locks.rs);
                                psoharness\; work\ (scratch: archive\, converted\, sysinternals\; ignored)
      (the per-card compiled caches are NOT here: they live in Game\Caches\<card>\, e.g. "Nvidia 3050"; not in git)
      Data\profiles.json                launcher profiles only (not in git).  The saves are NOT here any more: Game\Player Data\<card>\ (see below)
      logs\  Icons\             play.log, game-repair.log;  the cover art and icon (not in git)
<backup drive>\AGT 6 MASTER GAME FILES\   master game files: read-only, never modify (config\vicecity.ini game_source points here)
```Every shell call starts with `Set-Location "<ROOT>\Runtime"`; cargo commands: `Set-Location "<ROOT>\Runtime\source"`.
`%USERPROFILE%\Documents\AGT 6 EXAMPLE` is the user's template of this layout.

## 2. Hard rules

- Never close `herdr-app`. Stop only `vicecity`, `vicecity-x`, `vicecity-diag`. Do not close or minimise other apps.
- One game at a time; a test run is at most 3 minutes (a soak run needs the user's OK).
- Do NOT build or warm up caches (`-Warmup`, preload, repeated first runs) unless the user asks: they decide when. **EXCEPTION, 12 Dec 2026 night: the user authorised the unattended first game session (cache builds on both cards, the candidate build, V1 and the A/B tests: `tools\night-run.ps1`). The rule stands again afterwards.**
- Never ask the user to test; you launch, watch (recordings) and judge yourself. Ask only for decisions that change the picture.
- Git: the project repo is the WHOLE `Lowend_ViceCity` workspace, but only `Game` (one text file), `Runtime` (the program), `Tests` (one text file), `README.txt`, `README FILES` and `ViceCity.exe` are pushed (section 0: what goes to which repo). Push only through `AI Files\Tools\push-project.ps1`, only after a clear improvement. Never push `.md` files, AI-tool folders
  (`.kilo .claude .agents .opencode .cursor ...`), chat logs, binaries, game files, caches, logs or videos. Account is
  **TobyToadLive** (if "Select an account" appears: TobyToadLive, Continue; never `bb5760057-maker`).- Never `git checkout` a file to undo your own edit (the tree has uncommitted work). Never merge upstream; port by file.
- Deploy only tested builds to `bin\vicecity.exe`. Cargo bakes the repo path into build scripts: after moving the repo, `cargo clean`.
- **Update the MDs AS YOU WORK, after every finished step** (LOG.md via `tools\add-log-entry.ps1 -Add`, Plan.md and AGENTS.md when a path, tool, rule or state changed). Never leave this for the end of a task: the user should not have to remind you. A task is not finished until the three MDs say what is true now.
- Update only the MDs your change touches (table in Plan.md section 3); LOG.md only through `tools\add-log-entry.ps1 -Add` (continuous, appended). Keep entries short; delete obsolete lines.
- Never modify the F: master game files; never delete caches or saves without asking.

## 2a. Direction from the user (12 Dec 2026): read before acting

Full text: Plan.md section 1a. In short: (1) the repos in `GitHub\Repos` are raw material for ONE pipeline: migrate what is useful by the normal loop, delete a repo only after that (12 Dec 2026: the 15 DROPPED repos were deleted with the user's go; the rest only after migration, and never without the user's go); (2) the end state is a morning check for NEW upstream patches only, which you read fully, remember, then keep or remove by usefulness to our Low/Mid/High, AMD/NVIDIA/Intel/Mac pipeline; (3) do NOT recreate the GitHub page, rewrite its README or run `push-project -Fresh` until the user says the system works (the page is remade last, private); (4) Plan.md, AGENTS.md and LOG.md must stay plain and universal, readable by any AI and by the end user; fold facts from other helper `.md` files into them; (5) never leave duplicate copies of the same thing on disk.
## 3. Toolchain / build / verify

- Run every cargo command from `Runtime\source` (`Set-Location "<ROOT>\Runtime\source"`); the built `vicecity.exe` is `source\target\release\vicecity.exe`, copied to `bin\vicecity.exe` (`setup.ps1` does it). Pinned by `rust-toolchain.toml`: Rust 1.98.1, target `x86_64-pc-windows-msvc` only. Edition 2024, resolver 3. `Cargo.lock` is git-ignored.
- Setup of a fresh clone: `launcher\setup.ps1` (see README FILES\README - Players.txt). Building runs `apps/vicecity/build.rs`, which compiles
  `shaders/replace` with dxc (newest Windows Kit, or `DXC`, else PATH) and also builds `no-ray-query` copies of the tracing
  replacements (`shaders/replace/no_ray_query.hlsli`) into `target/shader-replace/`; copy that folder to
  `bin\shader-replace\`. `crates/vicecity-core/build.rs` embeds `locales/*.json` (invalid JSON breaks the build).
- Run in this order before claiming success: `cargo test --workspace` (7 groups) / `cargo check --workspace --features diagnostics` /
  `cargo test -p vicecity-shader --features diagnostics` / `cargo build --release -p vicecity --features "hwrt subrender"`.
- Features: `diagnostics` (debug logs, counting allocator, debug switches), `tracy`, `aftermath`, `subrender` (parallel
  command recording), `hwrt` (DXR 1.1). Profiles: `--profile diag` (release + diagnostics), `--profile tracy`.
- Format with `rustfmt` (`max_width = 100`); workspace lints deny `unsafe_op_in_unsafe_fn` and `unused_must_use`.
- Runtime behaviour is driven by `VICECITY_*` env vars (was `LARP_*`); a guardrail flags undocumented new ones: document or drop dev-only vars.

## 4. Crate map (`crates/vicecity-*`, app `apps/vicecity`)

`core` paths, logging, i18n, the `.vicecity-root` policy - `pe` read-only PE32+/COFF analysis - `loader` maps and runs the
title image - `hle` Xbox system API, input, settings (the ~ screen) - `gpu` D3D12.X to host D3D12 (pipelines, memory, upscalers) -
`shader` Xbox shader containers to DXBC/DXIL - `formats` texture layouts, compressed textures, audio codecs - `pipeline`
offline conversion cache - `game` title-specific patches - `tracy` profiler hooks.

## 5. Data / safety policy

- `.vicecity-root` in `Runtime\source` marks the source tree (it moved there with the workspace; `bin`, `logs`, `launcher` are outside it). The runtime refuses to write game-derived output below it
  EXCEPT the folders `Caches` and `Data` (`crates/vicecity-core/src/policy.rs`, `ALLOWED_FOLDERS`, case-insensitive).
  The saves, `settings.ini` and the game's logs live in `Game\Player Data\<card>\` (12 Dec 2026; NOT `Game\Data`: the game has its own `data` folder and Windows names are case-insensitive); `check-game.ps1` never touches `Game\Caches` or `Game\Player Data`. Game data and caches are reached through `VICECITY_GAME_DIR`, `VICECITY_CACHE_DIR`, `VICECITY_DATA_DIR`; `launcher\start-game.ps1`
  sets them per card. `vicecity config` prints and checks them; `vicecity adapters` lists the cards (the order
  `-AdapterIndex`/`VICECITY_ADAPTER_INDEX` counts).
- Per-card names: vendor + model from the adapter list ("Nvidia 3050", "Nvidia 1650", "AMD 6700 XT"); compiled pipelines are
  card- and driver-specific.
- Never commit binaries/archives (`.exe .dll .pdb .zip`); `.github/CODEOWNERS` gates admin paths (`.github/`, any `Cargo.toml`,
  `**/build.rs`, launcher/shell scripts, `crates/vicecity-gpu/src/pipeline/blobs.rs`, shaders).

## 6. Tools and exactly how to use them

Everything is run from the repo folder (`Set-Location` to it first). Scripts: `bin\` = the game's own launchers, `tools\` =
our helpers, `launcher\setup.ps1` = fresh-clone setup. Order of a normal pass: edit -> build/test -> `tools\run-test.ps1` -> look at the
sheet -> `tools\add-log-entry.ps1 -Add` -> (if a clear improvement) `AI Files\Tools\push-project.ps1 -Push`.

**Starting the game (people and agents)**
- `ViceCity.exe` in the workspace root (icon from `Icons\ViceCity.ico`, made from `Icons\Game Cover.jpeg`; source `launcher\ViceCity.cs`, built by `tools\build-launcher-exe.ps1`, neither exe nor Icons are pushed) starts the same screen as `ViceCity.exe` (double-click): profile screen (list of saved profiles: number = launch, N = new, D = delete, Enter = last used). With no profile yet it asks Series S or X, then which card, and saves the answer. Profiles live in `Data\profiles.json` (name, mode, card by name; never pushed). `launcher\play.ps1 -Profile "Name"` launches one directly, `-New` adds one.
  No questions: `launcher\play.ps1 -Mode S|X -Card <n>` (n = 1 for the first card in `bin\vicecity.exe adapters`). Extra switches pass on:
  `-Windowed -Ultrawide -NoUpscale -LowAssets -Warmup -DryRun`.
- `launcher\start-game.ps1` is the low-level script behind it: `-SeriesS` (game sees a Series S, else X), `-AdapterIndex N`, `-Cache <name>`,
  `-Exe <path>` (a test build), `-Profile` (needs the diag build), `-Set "NAME=v;NAME2=v"` (extra `VICECITY_*` env for one run),
  `-Warmup` (build this card's pipeline cache and exit; 10-30 min; **only when the user asks**), `-DryRun` (print where the program,
  game, cache, saves, shader replacements, DLSS/FSR, log point, and whether each exists; starts nothing).
- Where it reads/writes: game = `config\vicecity.ini` (else `<Lowend_ViceCity>\Game`); caches = `Game\Caches\<card>` (card named like "Nvidia 3050");
  saves = `Game\Player Data\<card>`; options = `config\vicecity.ini`; log of the run = `logs\play.log` (rewritten at each start). `vicecity config`
  prints the paths the program itself sees.
- `launcher\setup.ps1 [-GameDir <dir>] [-Check] [-NoBuild]`: checks tools, makes folders, records the game folder, fetches the Agility SDK
  into `bin\D3D12`, builds, copies shaders. `-Check` only reports.

**Testing (agents)** - `tools\run-test.ps1 -Name <step> [-Gpu 1] [-NoVideo] [-Extra "-Exe <path> -Set "A=1""]`
Runs ONE game <= 3 min: launches via `start-game.ps1`, presses Enter through the menus, skips cutscenes, walks the same route
(`tools\send-input.ps1` sends the keys/mouse; the game must be the foreground window), records boot-to-close with the user's recording preset (`launcher\vc-record.ps1`: saved `record_*` settings, else the hardware scan; video or screenshots; encoded on the
card NOT under test when there is a second one), prints median ms / VRAM / refusals / crash. Output: `Tests\AI\Recordings_Photos\<step>\`
(`video.mkv` or `shot_*.jpg`, `play.log`, `sheet.png` = one frame per 6 s for video, read it with the `read` tool) and `Tests\AI\Logs_Notes\<step>.log`.
`-Gpu 1` = the second card. Compare two runs by cutting frames with `ffmpeg -ss <s> -i video.mkv -frames:v 1 -vf scale=640:360 -y NEW.png`
and stacking with `hstack`/`vstack` (always a NEW file name). Never start two games at once; never run a long cache build unasked. A run is a CLEAN measurement only when its summary says `memory: commit headroom stayed above 4 GB`; when it prints `MEMORY: ... NOT a clean measurement` (the game hit the Windows commit limit: RAM 32 GB + page file 16 GB = 48 GB, other programs hold about 26 GB, the game asks for 20-35 GB) throw the numbers away, free memory or raise the page file to 48-64 GB, and run again. 12 Dec 2026: the same route measured 46.7 ms (no recording), 56.6 ms (recording 30 fps), 377 and 626 ms (recording 15 fps) but ALL four had the warning, so they say nothing about the cost of recording.
**Recording (launcher feature, 12 Dec 2026)** - `launcher\vc-record.ps1` (library), the wizard page "Recording" (step 4 of 5, also Home > "Recording settings"), `start-game.ps1` (records a play session when `record_mode` is on; `-NoRecord`, `-RecordTo <folder>`) and `tools\run-test.ps1` (the AI's tests, same settings). Settings in `config\vicecity.ini`: `record_mode` off|video|screenshots, `record_gpu` auto|<card number> (which card ENCODES), `record_fps`, `record_width`, `record_quality`, `record_screenshot_ms` (lowest 17 = about 60 a second), `record_region`, `record_dir` (default `Tests\User\Recordings_Photos`). The hardware scan (`Get-VcRecordAdvice`) picks: a second card's video chip (NVENC/AMF/QSV, probed with a test encode) = video 30 fps 1920 wide; only the game's own card = ONE SCREENSHOT A SECOND plus the game's log (no video on the card that draws the game; the user can still choose video); a built-in graphics chip with an encoder (Intel Quick Sync, AMD AMF; `Get-VcEncodeOnlyAdapters`, NVIDIA excluded: its device number is unknown) counts as a second chip; no working chip = x264 video 20/15 fps by CPU threads, or a screenshot every 2 s on 6 threads or fewer; no ffmpeg = off with the install hint (`winget install Gyan.FFmpeg`). Capture is ffmpeg gdigrab. Tests: `tools\test-record.ps1` (25 checks, real capture included; `-NoCapture` for logic only), the wizard self-test, and `push-project.ps1` runs them when launcher or tools files change. AMD (AMF) and Intel (Quick Sync) command lines are built and unit-tested but have not been run on real AMD or Intel hardware. The game's `play.log` is copied into every recording folder (the pictures and the numbers belong together). MEASURED 12 Dec 2026: cost of recording on the 3050 is NOT known yet (all runs hit the memory limit, see Testing).

**Game folder check** - `launcher\check-game.ps1` runs automatically before every launch (from `play.ps1`; with `-DryRun` it only reports). It reads `config\game-layout.txt` (size and path of every game file) and, when a file is missing from its place but exists elsewhere inside `Game\` (wrong sub-folder, a wrapper folder such as `Game\Game\...`, different letter case), MOVES it to the right place. It FIXES the folder, it does not only look. RULES in order: R1 right size at the right place = untouched. R2 missing from its place but same name+size elsewhere in `Game\` = MOVED into place. R3 in place with the WRONG size and a good file exists elsewhere in `Game\` = the bad file is DELETED and the good one moved over it (an overwrite on purpose: keeping a bad file leaves the game broken). R4 missing or wrong and no good copy in `Game\`, but a source folder is set (`-Source` or first line of `config\vicecity.ini`, here the read-only master `<backup drive>\AGT 6 MASTER GAME FILES`, only ever READ) = COPIED from the source, size verified. R5 still missing/wrong = reported by name, exit code 1. R6 UNUSED files (not in the layout) = DELETED, each logged with its size, empty folders removed; only when `game_scarlett_master.exe` has the layout's size (same game version) AND the unused set is at most 50 files and 10 GB (otherwise nothing is deleted and `-ForceDelete` is needed). `-Check` reports all of it and changes nothing. Log: `logs\game-repair.log`. After a game update: `launcher\check-game.ps1 -WriteLayout`. Test it on a scratch folder with `-GameDir <dir> -Layout <file>`, never on the real `Game\`.

**Logging** - `tools\add-log-entry.ps1 -Add "text"` appends a dated entry to the END of `MARKDOWNS\LOG.md` (continuous, oldest first, never
edited); at 200,000 characters it clears itself after copying the old log to `tools\work\archive\LOG-<date>.txt`. `-Check` shows the size.

**Git** - `AI Files\Tools\push-project.ps1 -Push "what improved, with the number"` (clear improvement only) commits and pushes to
`TobyToadLive/Lowend_ViceCity` `main`; it refuses and unstages if a guard fails (binaries, game files, `.md`, AI-tool folders, chat logs,
machine paths in launchers/README, more than one README, missing required files, >25 deletions, broken Cargo manifests).
`-Fresh "message"` replaces the whole history with one new commit (clean slate; only when the user asks). `-Upstream` fetches the
LarpCity remote and lists its newest commits. Login = the stored TobyToadLive account (the script sends it as a one-off header; if a
Windows "Select an account" window ever appears, pick TobyToadLive, Continue).

**Research: repos and websites** - `AI Files\Tools\pull-repo.ps1 -Url <git url> -Group "<Group>" -Why "what to learn" [-Name n] [-Full]` clones (shallow by default) into `GitHub\Repos\<group>\<name>` and writes
one tab-separated line (date, name, group, url, commit, why) to `AI Files\Research\Repo lists\repos.txt` (groups: LarpCity, Translators and Emulators, D3D12 Reference, Game Tools, Other; layout in `AI Files\Research\Read me first.txt`); `-List` prints it, `-Update <name>` runs `git pull` and refreshes the commit.
`AI Files\Tools\index-site.ps1 -Add <url> -Note "why" [-Save]` records a page in `AI Files\Research\websites.txt` (`-Save` also stores its text in `Saved web pages\`);
`-Find <word>` searches the index and saved pages, `-Check` tests every link, `-List` prints all. To read pulled code use `grep` with `path` = `GitHub\Repos\<group>\<name>`
(the upstream copy still names things `larp-*`) and `read` with `offset`/`limit`; to find pages online use `websearch`, to read one use `webfetch`.
Workflow when something is slow or broken: `index-site.ps1 -Find`, `grep` GitHub, then websearch/webfetch, save what helped, write the verdict into Plan.md 5a. Pulled code
is reference only: copy it elsewhere, run `tools\rename-upstream-files.ps1` on the COPY, check its LICENSE before reusing code. Plan.md section 5a lists, per problem, the exact files to read.

**Upstream and renaming** - `tools\rename-upstream-files.ps1 -Path <folder>` converts LARP/Larp/larp and Victory names (content and file names)
to ViceCity, keeps "LarpCity" credit/URLs and LICENSE; run it on ANY upstream copy before comparing. Upstream clone: `GitHub\Repos\1 LarpCity (the base)\larpcity-upstream`.
The translator tag `larp` inside every shader (`emit/shader.rs`) must stay: the pipeline cache is named by shader bytes.

**Shaders and cards** - `tools\psoharness\target\release\psoharness.exe <adapter> <folder>` builds dumped `NAME.dxil` + `NAME.rs` (root
signature) pipelines on one card and reports refusals (how the GTX 1650 problem was found). Dump shaders with
`-Set VICECITY_SHADER_SAVE=<dir>` and read them with `dxc -dumpbin` (`C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\dxc.exe`).
`bin\vicecity.exe adapters` lists the cards. `tools\work\sysinternals\handle64.exe -nobanner <text>` shows which program holds a file/folder open.

**Build** - `cargo fmt`; `cargo test -p <crate>`; `cargo test --workspace` before deploy; `cargo build --release -p vicecity --features
"hwrt subrender"`; copy `source\target\release\vicecity.exe` to `bin\vicecity.exe` and `source\target\shader-replace\*` to `bin\shader-replace\` (game closed); run the cargo commands in `Runtime\source`.
Profiler build: `cargo build --profile diag ...` -> `bin\vicecity-diag.exe`. After MOVING the repo run `cargo clean`.

**Editing in PowerShell (traps)** - Rust files are CRLF: use `edit`, or normalise `\r\n`, replace, write back. In double-quoted strings use `` `n ``
(`\n` is a literal backslash-n) and `${name}:` (`$name:` is a drive); `$f` and `$F` are the same variable; `-replace` ignores case (`-creplace`);
`Del` is an alias of Remove-Item, do not name a function `Del`. Processes started from a tool call die when the call ends: run long jobs as a
background shell command. Closing a game: `Get-Process vicecity | Stop-Process`.
## 7. What an agent must know about the history (details: LOG.md)

- Started from a snapshot of a different fork of the LarpCity runtime; our tree differs from upstream `main` in ~340 source files.
  Upstream (LarpCity, `git.larpcity.xyz/larpcity/larp`, v1.3.1-rc.4 on 10 Dec) is evaluated and ported by file, after
  `tools\rename-upstream-files.ps1` converts its names. A clone is in `GitHub\Repos\1 LarpCity (the base)\larpcity-upstream` (refresh: `AI Files\Tools\pull-repo.ps1 -Update larpcity-upstream`).
- Our own changes: per-card launcher; `VICECITY_ADAPTER_INDEX` and `vicecity adapters`; 2560x1080 ultrawide start fix; the
  title's full streaming pool with overflow textures in PC memory (`d3d12ma/shim.cpp` `pc` pools, `cardmem::may_grow`); no mip
  drop on 6 GB cards; smaller layer heaps below 6.5 GB; a no-DXR path so the GTX 1650 renders correctly (translator emits no
  ray-query ops without DXR, tracing replacements get `no-ray-query` builds, structure views bound null); Caches/Data policy
  exception; the ViceCity rename (see Plan.md 7 "rename traps").
- Measured dead ends: 720p output, lowered title settings, 64-wide emulation, lock-free refusal, geometry in PC memory on the 1650.
- State and next steps are ONLY in Plan.md (sections 2 and 5) and its handoff prompt (section 10).

## 8. Morning patch watch, research and chat backup (folded in from the project skills; any AI can follow this without a skill tool)

**Morning patch watch (first thing every session, and the daily 09:00 task does it too).**
1. `powershell -File "AI Files\Tools\patch-watch.ps1"` (a repo that is not on this PC is first cloned shallowly from its url in `repos.txt`: the BOOTSTRAP, so nothing has to travel with the repository; once a day; `-Force` to repeat, `-Only <repo>` for one repo). It runs `git fetch` on every pulled repo, saves ONLY what is new as `AI Files\Research\Patches\<date>\<repo>.patch`, adds a `pending` line to `AI Files\Research\Patches\patches.txt` and brings the clone up to date. It never downloads a repo again.
2. For each pending patch: open its **port map** `<repo>.map.txt` first (it lists, for every changed upstream file, the file of OURS it corresponds to: `larp-gpu`/`darner-gpu` -> `vicecity-gpu`, `apps/larp` -> `apps/vicecity`; `ours-has-it` = read these first, `ours-missing` = a new feature here, `other` = docs/CI), then read the whole patch file, understand it, and remember what it changes (put the lesson into Plan.md section 5a or LOG.md).
3. During the normal code-test-debug loop decide: USEFUL to our pipeline (Low/Mid/High presets; AMD, NVIDIA, Intel, Mac) = keep and use it; NOT useful = remove. Record it: `patch-watch.ps1 -Review <repo> -Verdict keep|remove -Note "why"` ("remove" also deletes the patch file). Then clean up and carry on working.
4. When a whole repo has been used up by the pipeline, the user decides when it is deleted. Do not delete repos on your own.

**Migration ledger (read, use, then delete).** `AI Files\Research\Repo lists\repo-status.txt` holds one line per pulled repo: `status` (`pending` not read yet, `reference` read and still useful, `used-up` everything useful is in the pipeline, `dropped` read and judged not useful or a duplicate, `removed`), `taken` (what we used), `left` (what remains). `pull-repo.ps1 -Status` lists them with sizes and how much could be freed; `-SetStatus <name> -State used-up -Taken ... -Left ...` records a verdict (do this when you finish reading a repo); `-Remove <name>` deletes a `used-up` or `dropped` repo only (asks first; `-Yes` skips the question; a folder with no git remote is the ONLY copy and also needs `-Force`); it leaves the repo's line in the ledger as `removed`, a record in `removed.txt`, and takes it out of `repos.txt`. Only `pending` and `reference` repos are fetched by the morning watch and `-UpdateAll` (a repo nobody needs would only grow: one dropped repo had grown from 11.8 to 13.7 GB). NEVER remove a repo on your own: the user decides when (Plan.md 1a item 1). Tests: `powershell -File \"AI Files\Tools\test-repo-tools.ps1\"` (24 checks on a throwaway fake repo; the real ledger and index are restored exactly).

**Research (a problem needs outside knowledge).** Workspace `<ROOT>`, program folder `Runtime`. (1) See what exists: `AI Files\Research\Repo lists\repos.txt`, `index-site.ps1 -List`. (2) Search: `AI Files\Tools\index-site.ps1 -Find <word>` and grep over `GitHub\Repos\<group>\<repo>` (the upstream copy still uses `larp-*` names). (3) Not found: web search, fetch the best page, save it with `index-site.ps1 -Add <url> -Note "why" -Save`. (4) A whole project is worth reading: `pull-repo.ps1 -Url <git url> -Group "<folder name>" -Why "what to learn"` (shallow clone into `GitHub\Repos\<group>\<name>`; the four groups are `1 LarpCity (the base)`, `2 Xbox Series ports (same idea as ours)`, `3 Game file tools`, `4 Graphics references`). (5) Before using upstream code: copy it out, run `tools\rename-upstream-files.ps1 -Path <copy>`, check the licence. (6) Write the verdict (file, idea, won/lost/blocked, numbers) into Plan.md section 5a and, for a decision, LOG.md. Plan.md section 5a lists the first files to read for each problem (P0 to P8).

**Window wizard (the launcher GUI).** `ViceCity.exe` (window program, no console) opens `launcher\wizard.ps1`: Home (saved profiles + Play), 1 System (memory, cards, `setup.ps1 -Check` report), 2 Game (folder with `game_scarlett_master.exe`; saved to `config\vicecity.ini`), 3 Graphics (mode S/X, card, preset suggested from the card: under 5 GB Low, under 10 GB Medium, else High; profile name), 4 Play (build the program = `setup.ps1`, build the cache = `play.ps1 -Warmup`, Play = `play.ps1 -Profile`; each opens its own window). `ViceCity.exe -Console` (or any switch) opens the older console screen `launcher\play.ps1`. Shared logic is in `launcher\vc-profiles.ps1` (cards, `Data\profiles.json`, preset suggestion, game-folder test, setup report); `play.ps1` and the wizard both use it. Test without a display or a game: `powershell -File launcher\wizard.ps1 -SelfTest` (21 PASS/FAIL checks on a temporary profile list; never launches anything). Test `play.ps1` ONLY with `-DryRun` or `-Print` together with `-DryRun`: a plain run executes `check-game.ps1` for real (it moves, overwrites and deletes game-folder files by its rules). `check-game.ps1` leaves the project's own `Game\START HERE.txt` alone (the old Game\README.txt moved to README FILES).

**Detail sets (Low-preset ideas, from JustCity).** `launcher\vc-detail.ps1` lowers the title's own detail settings through the per-card `Game\Player Data\<card>\...\settings.ini`: set `SmallCard` (what `-LowAssets` asks of a 4 GB card) and set `Potato` (`start-game.ps1 -Detail Potato`, or `detail = potato` in a preset; ported from the JustCity Potato level: object distance 0.25, small-object cull 4, vehicle LOD bias 1, grass 0.25, local/sun shadows and fog low, 1 HD vehicle; each at the nearest value the file allows). Only keys still at `default` are changed (a hand-set value is left alone) and they go back to `default` when the set is off; where both sets are asked for, Potato's value wins. `-DryRun` writes nothing. NOT measured yet: on the GTX 1650 the frame is pixel-bound, so Potato may gain nothing there; it is meant for CPU/draw-bound PCs. The user's game test decides whether a preset should use it. Tests: `tools\test-launcher.ps1` (every key exists and every value is allowed in the real settings.ini; apply, leave hand-set values, put back).

**Texture-streaming limits (opt-in, from JustCity/ReVIctory).** `apps/vicecity/src/stream_limits.rs` (data in `vicecity_game::hooks::StreamLimits`, retail build only, called from `run.rs` after `lod_scale`) raises the title's console-sized streaming limits at load: `VICECITY_TITLE_STREAM_RING=<16..64>` (the batch ring of 16; with all slots in flight the next batch waits), `VICECITY_TITLE_TEX_JOB_CAPS=<1..4>` (x the per-frame caps of a texture job list: 1,024 pages, 512 changes, 128 new textures) and `VICECITY_TITLE_TEX_POOL_MB=<1024..6236>` (lowers the texture level pool limit; never raised). Every switch is off by default. Set them with `start-game.ps1 -Set "VICECITY_TITLE_STREAM_RING=32;VICECITY_TITLE_TEX_JOB_CAPS=2"`. Each window's bytes are compared whole before any write; another build is left alone and said so. Verified: all three windows match the bytes of this PC's `game_scarlett_master.exe` (checked twice: a PE parse in PowerShell and the Rust test `the_windows_are_in_the_retail_executable`), 8 unit tests pass. NOT measured in the game: JustCity runs ring 32 and caps 4 and reports fewer late textures (one RTX 4050 6 GB run, by eye); the user's test decides whether a preset should set them.

**System facts (CPU, disks, free space).** `launcher\vc-profiles.ps1`: `Get-VcCpu` (name, cores, threads, tier; a WARNING under 8 threads), `Get-VcStorageType <path>` (SSD, HDD or Unknown, non-admin, through partition -> disk -> physical disk; verified against Windows on all four drives of the author's PC), `Get-VcStorageNote` (a WARNING when the game or the caches and saves are on a hard disk: the game streams a lot), `Get-VcFreeSpaceGb` and `Get-VcFreeSpaceNote` (a WARNING under 15 GB free where the caches live: 6-7 GB per card, growing). Shown by the wizard's System page and by `setup.ps1` step 5b; they warn, never block. Ideas from VIctory-Hydra's Auto-Tune (CPU tiers, drive type) and foxhound (SSD and free-space need). Not ported: Auto-Tune's worker-count tiers (pipeline, land, DirectStorage workers by CPU tier): unmeasured, and most of those knobs do not exist in our runtime.

**Support preflight.** The program refuses a card without hardware mesh shaders (SM 6.6) or `SV_Barycentrics` (`vicecity-gpu/src/host.rs required_shader_caps`: no software fallback): NVIDIA GTX 9xx/10xx, AMD RX 400/500, Vega, RX 5000 (RDNA 1), Intel UHD/Iris Xe. `launcher\vc-profiles.ps1` `Get-VcSupport` / `Get-VcSupportNote` judge this from the card NAME (first matching rule wins; Supported, Unsupported or Unknown) so the user is told BEFORE a long cache build: the wizard shows a red NOT SUPPORTED notice (System and Graphics pages), `play.ps1` prints it in yellow, `setup.ps1` prints a WARNING line (it does not make setup NOT READY: the name is a guess, the program's own probe at start is the authority). 29 name cases in `tools\test-launcher.ps1`.

**Vendor awareness (AMD, NVIDIA, Intel, other).** `launcher\vc-profiles.ps1`: `Get-VcVendor` (PCI id 0x10de/0x1002/0x8086, else the name), `New-VcCard` (Name, Mb, Vendor, Rtx), `Get-VcRequiredUpscalers` (same rule as `start-game.ps1`: DLSS on RTX cards, FSR on every other card; mixed PC = both), `Get-VcVendorNote` (one plain sentence per card, shown by the wizard). `launcher\setup.ps1` step 4 asks only for the DLLs the cards use and prints "not needed" for the other set; `setup.ps1 -Check -PretendCard "AMD Radeon RX 6700 XT"` (comma list for several) shows the report for a PC you do not have. Unit tests: `powershell -File tools\test-launcher.ps1` (43 checks: vendors, upscaler files per PC, notes, presets, profiles, game-folder test, setup report for AMD/Intel/RTX PCs). Mac is not native (Plan.md 1a item 8).

**Installer.** `launcher\install.ps1` (the wizard's step 4 "Install and build the program" runs it): prints the plan (Visual Studio Build Tools C++ workload, Rust/rustup, Git, Windows 10/11 SDK for dxc: "already there" or "WILL INSTALL" with size and winget id), installs the missing ones with winget after asking (`-Yes` = no questions), then runs `launcher\setup.ps1` (folders, game folder, Agility SDK, build of `bin\vicecity.exe`, shaders and `ViceCity.exe`) and ends with READY or NOT READY (exit code 0 or 1). `-Check` changes nothing; `-Simulate cargo,dxc,vs,git` shows the plan as if those were missing (test only, installs nothing); `-NoBuild` skips the cargo build; `-GameDir` names the game folder. It never touches game files and never downloads NVIDIA or AMD files (the DLSS and FidelityFX DLLs are reported by setup with where to get them). Tested 12-11: `-Check` and `-Yes -NoBuild` on this PC (all present) = plan, setup, READY, exit 0; `-Simulate` lists 4 installs and installs nothing.

**Memory preflight.** `launcher\vc-config.ps1` `Get-VcMemory` (RAM + page file = commit limit; warns under 48 GB because one run of the title committed 35 GB and a full commit crashes the process with no card error). `launcher\setup.ps1` prints it as step 5 and `launcher\start-game.ps1` shows the warning before each start. Idea from darner's low_commit warning. It only warns.


## 9. Git scripts for the end user (any AI follows this; all live in `AI Files\Tools`, run from any folder with `powershell -File`)

The user never types git. The AI runs these, in this order of need. Every script refuses rather than guess; read its refusal and fix the cause, never bypass a guard.

| Job | Command | What it does and guards |
|---|---|---|
| Rehearse a push | `push-project.ps1 -Check` | runs every guard, commits and pushes nothing. Refuses when the root `README.txt` or a file of `README FILES` is missing, when another readme exists outside `README FILES`, when anything under `Game\` (except `START HERE.txt`) or `Tests\` (except `About the test folders.txt`) or `AI Files\` or `GitHub\` is staged, or when a binary, `.md`, cache, save, log or chat file would go |
| Publish an improvement | `push-project.ps1 -Push "what improved, with the number"` | commit and push to `main` of `TobyToadLive/Lowend_ViceCity`; only for a CLEAR improvement (Plan.md section 3); runs the tests itself |
| Clean-slate history | `push-project.ps1 -Fresh "message"` | replaces the whole history with one commit; ONLY when the user asks |
| Look at upstream | `push-project.ps1 -Upstream` | fetches the LarpCity upstream and lists its newest commits (read only) |
| Morning check | `patch-watch.ps1` | downloads only NEW upstream patches into `AI Files\Research\Patches\<date>\` and lists them in `patches.txt` as `pending` (daily task `ViceCityRepoUpdate`, `-InstallDaily`) |
| Reference repos | `pull-repo.ps1 -Url <git url> -Group "<Group>" -Why "..."`, `-List`, `-Status`, `-SetStatus <name> -State pending\|reference\|used-up\|dropped -Taken "..." -Left "..."`, `-Remove <name>` | `-Remove` only for `used-up` or `dropped`, asks first, a repo with no remote also needs `-Force`; NEVER remove without the user's go |
| Research pages | `index-site.ps1 -Find <word>`, `-Add <url> -Note "why" -Save` | offline index of saved web pages in `AI Files\Research\Saved web pages` |

Rules: the git root is the whole workspace, what is ignored is defined ONLY in `ignore-rules.txt` (`git config core.excludesFile`, set by `launcher\setup.ps1` and `push-project.ps1`), empty folders every PC needs are in `empty-folders.txt`. Push only as `TobyToadLive` through `push-project.ps1`, never with a raw `git push`. Game files and `Game\Caches` are local only (back them up by copying the `Game` folder). Tests for these scripts: `test-repo-tools.ps1`, `test-patch-watch.ps1`, `test-vodka-compare.ps1`, and `push-project.ps1 -Check`.

The skill files `AI Files\Skills\vicecity-research` only point here.

**Memory and the page file (12 Dec 2026).** The game asks Windows for 20-35 GB of commit and the commit limit is RAM + page file (here 32 + 16 = 48 GB); with other programs holding 17-27 GB the game was starved in measured runs. `launcher\vc-config.ps1` `Get-VcMemory` reports FreeGB, `Advice` (page file too small: wanted = 64 GB minus RAM, `Get-VcPageFileNeedGB`) and `HeadroomWarn` (under 24 GB free). `launcher\set-pagefile.ps1` (`-Check` reports, no admin; plain run asks for administrator rights through UAC and sets a FIXED size on the system drive; effective after a RESTART). The wizard System page shows a yellow notice with a "Raise page file..." button, `setup.ps1` and `start-game.ps1` print the advice. Closing big programs (AI models, browsers) before a test is the other fix. Never change the page file or restart the PC without the user.

**Git login (first AI run on a PC; user rule, 12 Dec 2026).** Run `AI Files\Tools\check-git-login.ps1` before the first git action of a session (it never prompts or hangs; the token is not shown). Exit 0 = a GitHub login for `TobyToadLive` is stored on this PC: go on. Exit 2 = NOT signed in: stop and ask the user to sign in on THEIR screen (`git credential-manager github login`, or push once from Git GUI or GitHub Desktop), then run it again; never try another way, loop, or handle a password or token. Exit 3 = a login window is waiting on the user's screen: ask them to finish or close it. Every project script sets `GIT_TERMINAL_PROMPT=0` and `GCM_INTERACTIVE=never`; never call raw `git fetch`, `pull`, `push` or `ls-remote` against GitHub without them (a hidden login window hangs the call: it happened on 12 Dec 2026). For "is there an update" use `launcher\vc-update.ps1` (`Get-VcUpdateStatus`, `Install-VcUpdate`: hard time limits, no prompt).

**In-game UI design pictures (12 Dec 2026).** `Runtime\tools\design\ingame-ui-mockups.ps1` draws the planned F10 screens (Graphics tab = frame generation, upscaling, Reflex and the Off / Basic / Advanced performance overlay toggle; Controls tab with keyboard and gamepad sub tabs and a controller picture) and the two overlay sizes, in the Rockstar-style dark theme (near black, yellow #FCAF17, pill buttons) over a real game frame into `Tests\AI\Recordings_Photos\ingame-ui-design`. They are the spec for Plan.md section 6; the Rust code is NOT started and waits for the user's approval of the pictures. Backdrop: cut a frame with `ffmpeg -ss <s> -i <test video> -frames:v 1 backdrop.png`.

**Launcher and recording tests (run them after ANY change under `Runtime\launcher` or `Runtime\tools`; `push-project.ps1` runs them itself when launcher or tools files changed).** `powershell -File Runtime\tools\test-launcher.ps1` (profiles, editor functions, memory, page file, support notes), `Runtime\tools\test-record.ps1 [-NoCapture]` (hardware scan, command lines, saved settings, record toggle, a real capture), `Runtime\launcher\wizard.ps1 -SelfTest` (121 checks of every page, the Settings screen, the dark theme, the slim title bar, the round drop-downs and their list, the cover art fit, maximise and restore, the two round (i) icons, Advanced settings, the Profile Editor, the update notice; it saves and restores `config\vicecity.ini`, so NEVER run two self-tests or `test-record.ps1` at the same time: they share that file), `Runtime\tools\test-advanced.ps1` (the game's settings.ini read and written, on temporary copies), `Runtime\tools\test-saves.ps1` (importing a save: the game's own save rules, import, verify, delete-the-original safety; read-only on the real saves), `Runtime\tools\test-update.ps1` (update check against real temporary git repositories). To SEE a page: `wizard.ps1 -SelfTest -Snapshot <png> -SnapshotPage Home|System|Game|Graphics|Recording|Build|Settings|Advanced|ProfileEditor ` (renders off-screen, nothing flashes) and open the picture with the read tool. Output must end with `0 failure(s)`.

**In-game settings screen (12 Dec 2026, deployed).** Only the ~ key (VK 0xC0) opens/closes it; F10/F3/F9 are inert and Esc is the game's. Open and close each send the title one Esc (gameinput::press_pause, 120 ms Menu press that bypasses the menu's input block) so the title's own pause menu pauses the game. Code: settings/look.rs (Social Club painter, LAYOUT, design_label/pretty, mouse via Hit/HITS), settings/menu.rs, settings.rs (launcher env values for upscaler, mode, sharpening, frame generation/generator and Reflex are only START values: the screen changes them live). Test: `Runtime\tools\run-test.ps1` -Name x -Menu -Extra "-Exe <path>\vicecity-x.exe" (screenshots menu-*.png in the run folder; build the test exe with `cargo build --release -p vicecity --features "hwrt subrender"` in `Runtime\source`, copy it to `bin\vicecity-x.exe`; deploy by copying it over `bin\vicecity.exe`; the extra exes were deleted 13 Dec). The Controls tab is `settings/look/controls.rs` (key grid, gamepad drawing, Hit rows >= 1000 are its places; `mouse::set_slot` sets one key of a binding). The mouse is measured over the picture, not the window (`mouse::menu_pointer(aspect)`): the game is drawn 1920 wide with bars in a wider window. The loading bar is `overlay/painted/progress.rs` (bottom left, `overlay::show_progress`). Harness: `tools\send-input.ps1` Focus clicks at x 2200 (the game area) because another window can cover the middle.

**Releases (13 Dec 2026).** `Runtime\tools\make-release.ps1 [-Version x] [-Build] [-SkipTests]` = tests (cargo, test-launcher, check-mds, wizard self-test), stage the user tree in `GitHub\Releases\ViceCity-<v>`, refuse to continue on a profile path / e-mail / author config / source / .git in it, zip it, build `ViceCity-Setup-<v>.exe` (`tools\build-installer-exe.ps1` + `installers\Setup.cs`), build the EXPERIMENTAL self-contained `ViceCity-Linux-<v>.tar.gz` (`installers\install.sh`) and `ViceCity-Mac-<v>.zip` (`installers\install.command`), each with INSTALL.txt and the portable zip, SHA256SUMS. `make-release.ps1 -Sign` code-signs `ViceCity.exe`, `vicecity.exe` and the installer with `signtool` when the OWNER's certificate is named in the environment variable `VICECITY_SIGN_ARGS` (the signtool arguments without file names; no certificate or password is ever stored in a file or committed); without a trusted certificate the files stay unsigned and Windows warns "unknown publisher". A release holds those four downloads plus `SHA256SUMS.txt`; after a rebuild delete the old assets and upload all five again (the hashes change). Test the installer with `ViceCity-Setup-<v>.exe /silent /dir <fresh folder> /nolaunch` then read `Runtime\logs\install.log` there. The wizard self-test assumes a configured game, so it fails in a fresh install (expected). Releases are uploaded by hand on the Releases page (outward-facing: ask first). Old runtimes were archived to `<backup drive>\OpenCode_Backup\Old Runtimes` and removed from `GitHub\Repos`; the 13 shallow clones stay (they are the base the patch watch diffs against).
