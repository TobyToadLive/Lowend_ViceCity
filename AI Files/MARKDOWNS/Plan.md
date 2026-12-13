# ViceCity - Plan (v7.0)

Single source of truth. Read sections 1-4 to continue the work. `LOG.md` is the run log (what happened,
newest first), `AGENTS.md` is the operating manual for any AI agent (layout, rules, commands).
**Markdown files live ONLY in `<ROOT>\AI Files\MARKDOWNS`** (this folder). Never create `.md` files
inside `<ROOT>`. (Until the final GitHub step they are not pushed to the main repository; item 14 of section 1a: afterwards `AI Files\MARKDOWNS` ships with it.)
**What these files are for:** they are the END USER'S AI programming loop (an AI reads them and runs the same code-test-debug loop that built this). Keep them CURRENT on the open problems and where performance can still be found, dense, one fact once, and exact about which tool to use and how, so any AI, even a weak one, follows them without guessing.

**PROJECT LOCATION (moved 12-11 from Documents):** the whole workspace lives in `<ROOT>`. It is a write-protected system area for new top-level folders (creating one there needs an admin prompt), but everything inside the workspace is writable by the user (the moved folders kept their permissions and the workspace root grants the user full control), so builds, caches, saves, logs and pushes need no admin. Do not create anything directly in `Personal Projects` itself. After ANY move of the workspace: re-run `launcher\setup.ps1`, re-register the tasks (`AI Files\Tools\the owner's backup script -Install`, `AI Files\Tools\pull-repo.ps1 -InstallDaily`), recreate the skill junctions in `~\.claude\skills` (they point into `AI Files\Skills`), set `game_dir` in `config\vicecity.ini`, and `cargo clean` before the next build (cargo bakes the path into build scripts).

**Skills, MCPs, chats:** see AGENTS.md section 0. Skills are in `<ROOT>\AI Files\Skills`, MCP configs in `<ROOT>\AI Files\MCP`, chat backups OUTSIDE the project in `<backup drive>\OpenCode_Backup\Chat Session To Migrate Back` (moved 12 Dec 2026 for the move to Linux; hand-off in `<backup drive>\OpenCode_Backup\Linux  Migration\MARKDOWNS\HandOff.md`). Nothing in `AI Files`, `GitHub`, `Game`, `Tests` (contents), Caches or Data is ever pushed to the MAIN repo. `AI Files` (md files, skills, MCP, Tools = scripts + tests, Research = repo lists, patches, saved pages, game manifest) is backed up to F: by the owner's backup script (runs after every 3-hourly chat backup); the private repo MD-Game it used to be pushed to was DELETED on 12 Dec 2026 (history: `AI Files history.bundle` on F:). The game files can not go to GitHub (208 GB, 71 GB single files, 100 MB limit): the user backs those up themselves.

**Research material:** every reference repository is downloaded to `<ROOT>\GitHub\Repos\<group>\<name>` (tool `AI Files\Tools\pull-repo.ps1`), and every useful web page is listed (and optionally saved as text) in `AI Files\Research\websites.txt` (tool `AI Files\Tools\index-site.ps1`). The repo list is `AI Files\Research\Repo lists\repos.txt`. **Always look there first** (section 5a) before inventing a fix: a solved problem is usually already in one of those repos.

---

## 1. Goal and definition of done

Run the Xbox Series title natively on Windows through the **ViceCity runtime** (this project; formerly
"larp"/"VIctory", a joint recompilation runtime of the community's efforts and the owner's own work) on **both** cards, each tested separately:

| Card | Role |
|---|---|
| RTX 3050 6 GB (adapter 0) | main card, has DXR |
| GTX 1650 4 GB (adapter 1, `-AdapterIndex 1`) | no DXR, PCIe x4 |

The repo is for ANY card: caches and saves are per card, named from the card automatically.

**Done only when ALL hold, on each card, 1080p full screen (2560x1080 ultrawide also works):**
1. **Speed:** walking the fixed prison route, median frame <= 33.3 ms AND 95th percentile <= 36 ms (30 fps).
2. **Quality comparable to a PS5 launch-era / older title**, judged on the recorded contact sheet:
   textures sharp at normal viewing distance (no mush); no black, white or untextured surfaces; no missing
   meshes; lighting plausible (no black rooms or blown-out interiors); no flicker, shimmer or ghosting
   trails; HUD and subtitles intact; video cutscenes play.
3. **Stable:** 3 minutes without crash, then one soak run (the user must OK it first).
4. **F10 menu rebuilt** and organised (section 6).

**The development loop (section 3) is never exited until 1-4 hold.** If a step looks physically
impossible (e.g. the 1650), write the measurements into section 5 and keep looping on everything else;
ask the user only about trade-offs that change the picture.

## 1a. DIRECTION (user, 12 Dec 2026: this overrides older notes where they clash)

1. **One pipeline.** The reference repos in `GitHub\Repos` are read-only raw material. The useful parts are migrated into OUR pipeline by the normal loop (section 3: CODE, TEST, DEBUG, RESEARCH). When a repo is fully used up, it is deleted. The old repos are deleted once their good parts are in (the ledger `AI Files\Research\Repo lists\repo-status.txt` says which are used-up or dropped; `pull-repo.ps1 -Remove` does it, with the user's go). Nothing is lost by deleting a watched repo: `patch-watch.ps1` clones it again shallowly when it is needed. A repo with no git remote is the only copy: test it first (the two prebuilt runtime folders `Larp Runtime` and `LARP-no-rtx-v1.2` are old WORKING runtimes: run one on the same route as a baseline before deleting).
2. **Morning patch watch.** The end state of `GitHub\`: a small tool that, when an AI starts work on the runtime, checks each morning for NEW upstream patches only, downloads only those, the AI reads and understands them fully, remembers them, and during its usual code-test-debug loop decides: useful to our pipeline (keep and use) or not (remove). Then clean the files and go on working.
3. **Target.** One pipeline with Low / Mid / High presets, compatible with AMD, NVIDIA, Intel and Mac, with a proper installer, `ViceCity.exe` launcher, and a clean, simple startup wizard and GUI.
4. **Unified directory.** One organised folder layout (section 7) that can still fetch new repo PATCHES only and judge them for Low/Mid/High and each vendor.
5. **The GitHub page is remade LAST** (still PRIVATE), only after we are confident the whole system works: proper info and the directory layout the user asked for, so an end user runs the installer but sees the repo and every folder it downloads. A README explains how it works, what happens during install, how to install, and how to use the AI Files directory properly for anyone who wants to commit. Credits to everyone (owners, forkers, contributors, commenters of the source repos), then the user, opencode and Claude. Commits authored as TobyToadLive. Until then: no repo recreation, no README rewrite, no `push-project -Fresh`.
6. **The three MDs (Plan.md, AGENTS.md, LOG.md) are for the end user AND for any AI.** The user adds them to the final commit once we are 100% sure they are universal: all Claude and opencode information needed on this PC (MCPs, skills, custom Claude files, everything in `AI Files`), and a start-off prompt in section 10 that most if not any AI can follow. Write them plainly, no tool-specific assumptions, so other AIs do not make bad commits. Facts from any other helper `.md` (for example the skill files) should be folded into these core files, and every AI that works here keeps doing the same.
7. **Keep storage tidy.** Do not keep duplicate copies of the same thing (the user complained about this). Known waste, left alone until the user says: `Larp Runtime\Larp\cache` 4.7 GB (regenerated by the runtime), `GTA6-PC-Port-Archive` git history 10.9 GB, three copies of the LarpCity repo, `tools\work\archive` 155 MB.
   *Ledger 12-11:* `AI Files\Research\Repo lists\repo-status.txt` (AGENTS.md section 8). Of 30 pulled repos (20.5 GB): 14 reference, 5 DROPPED (larpcity-github-mirror, larp-explore, AnyPS5, SixNG, GTA6-PC-Port-Archive = 14.5 GB removable once the user says), 11 pending (unread; two plain folders with no remote: Larp Runtime 4.9 GB, mostly a generated runtime cache, and LARP-no-rtx-v1.2). Nothing has been deleted. Read since: VIctory-Hydra (reference: CPU tiers and drive detection taken), foxhound (reference: SSD and free-space check taken), ProjectReCity (DROPPED: a different architecture, Vulkan recompilation, does not boot). **12 Dec 2026, user go given: all 15 DROPPED repos were DELETED** (larpcity-github-mirror, larp-explore, AnyPS5, SixNG, GTA6-PC-Port-Archive, ProjectReCity, gta6-pc-port-hub, scarlett-xmem-explore, gta6-mod-sdk, bcpack-rs, rpf9-explorer, forge9, PercyStar, ttdpf-viewer and GTA6-Decompiled-Scripts, which the user ordered removed as an illegal tool; 14.9 GB freed; `AI Files\Research\Repo lists\removed.txt`). 15 repos remain (5.7 GB). gta6master-vodka was read and tested (`test-vodka-compare.ps1`): its pc-config keys are the trainer's own, 0 overlap with our 106 settings keys, nothing portable to the render pipeline; kept as reference. Still to test before deletion: `Larp Runtime` (only copy, pending) and `LARP-no-rtx-v1.2` (used-up) need a baseline run.

8. **Vendor status (12-11, honest).** NVIDIA: the only vendor measured (RTX 3050, GTX 1650). AMD: FSR upscaling (the runtime picks DLSS on RTX cards and FSR on every other card); the `amdxc64` null-pointer crash (RX 9060/9070) is guarded twice (`size_view_handle` plus the optimiser's index-kind guard); untested on real AMD hardware. Intel Arc: FSR, early support, untested; an iGPU with shared memory is too small. Mac: NOT native. The runtime is a Windows x86-64 D3D12 program; community Mac builds run a Windows layer (Wine/CrossOver through Rosetta 2, driving Metal) or are separate native-Metal rewrites (leads in `AI Files\Research\Patches\patches.txt`: MacBox GDK, BareMetalVI, larp-macos); the plan is a documented "runs under a Windows layer, unsupported" note first, no native port. Cards without mesh shaders or SV_Barycentrics (NVIDIA GTX 9xx/10xx, AMD RX 400/500, Vega, RX 5000/RDNA 1, Intel UHD/Iris Xe) are REFUSED by our runtime and by upstream larp (no software fallback); our two test cards have both. Only the pulled fork `victory-rx580` emulates mesh shaders (compute/vertex emulation, wave64 to wave32 lowering for Pascal, packed indirect draws): 24 files (about 81,000 lines of host code), 293 mentions, ~30 `VICTORY_EMU_*` / `VICTORY_MESH_*` knobs, reports 10-18 fps on an RX 580 8 GB with freezes and an experimental label, most of its optimisations default OFF. VERDICT (12-11): NOT ported now (weeks of work for a 10-18 fps result; the right time is after the caps of our two cards are met and measured); the repo stays as the only reference (delete only after a port or a decision to drop it). Done instead: the support preflight (AGENTS.md section 8), so these users are told before a long cache build. The launcher is vendor-aware: `launcher\vc-profiles.ps1` (`Get-VcVendor`, `Get-VcRequiredUpscalers`, `Get-VcVendorNote`), `setup.ps1` asks only for the DLLs the cards use (DLSS DLLs only with an RTX card, FidelityFX DLLs only with a non-RTX card), the wizard shows each card's vendor note. Tests: `tools\test-launcher.ps1` (43 checks).
9. **First game session (AUTHORISED by the user on the night of 12 Dec 2026: "cache on both GPUs yourself and do everything else"; run unattended by `tools\night-run.ps1`, whose log is `Tests\AI\Logs_Notes\night-run.log` and results `Tests\AI\night-results.txt`; afterwards the rule is back: never start it unasked).** State on disk 12-11 ~22:30: `bin\vicecity.exe` is the 19:24 build (the user's caches belong to it); ALL source changes since then (optimiser ports 1-3, stream limits, launcher) are NOT in it. The 3050 cache has a post-rename image file and a short boot; the 1650 cache has none since the rename. Order, one game at a time, 3 minutes each, with `tools\run-test.ps1 -Name <step> [-Gpu 1]`:
   - **V1 (baseline, the existing exe, both cards):** `-Name v1-3050` and `-Name v1-1650 -Gpu 1`. Fix whatever the rename broke. Record median ms and sheet.png in Plan.md section 2.
   - **Candidate build (ask the user first: it needs a NEW cache per card, 10-30 min each):** `cargo build --release -p vicecity --features "hwrt subrender"`, keep the 19:24 exe as `bin\vicecity-baseline.exe`, run the candidate with `-Extra "-Exe source\target\release\vicecity.exe"` (its own cache entries; the baseline's stay valid), `play.ps1 -Profile <name> -Warmup` once per card, then compare `-Name cand-3050` against v1. Wins to look for: shader dump size (`VICECITY_SHADER_SAVE`), median ms; picture identical (compare sheet.png).
   - **Then, each ONE switch on the candidate, against cand:** `-Detail Potato`; `-Set "VICECITY_TITLE_STREAM_RING=32;VICECITY_TITLE_TEX_JOB_CAPS=2"`; the write-back cost (`-Profile`: is `Shadow::gpu_writes` a top item?). Keep a switch only if the median drops and the picture is not worse; otherwise log it as lost.
   - Safety: stop only `vicecity`, `vicecity-x`, `vicecity-diag`; run `play.ps1` with `-DryRun` for anything that is not a real game start (a plain run executes the game-folder check for real).

10. **The shipping model (user, 12 Dec 2026): what the finished repository does.** ONE unified repository, no old repos inside it. (a) **A normal user** has only their own game backup: they run `installer.exe`, which pulls everything from the git repository and organises it in Program Files the way the author's PC is organised (`<ROOT>` = `C:\Program Files (x86)\Personal Projects\Lowend_ViceCity`), checks the PC (`install.ps1`: tools, memory, disks, support), builds, and opens `ViceCity.exe` (the wizard). When the layout changes in a later update (a new root folder, moved folders), the installer and the updater follow the layout files kept IN the repository (`AI Files\Tools\empty-folders.txt` for the folders, `config\game-layout.txt` for the game), not a hard-coded list. (b) **A developer with an AI** starts the AI with the Plan.md handoff prompt; its STEP 0 runs `patch-watch.ps1`: it clones the watched repos shallowly the first time (the list and urls are `AI Files\Research\Repo lists\repos.txt`), later only NEW patches, each with a port map (upstream file -> our file), the AI reads each patch fully, remembers it, decides keep or remove, and works the code-test-debug loop on top. That is what keeps commits good. (c) The launcher is the front door for both; the F10 settings menu gets reworked later (Plan.md section 6). **State 12-12:** `install.ps1`, `ViceCity.exe`, the wizard, `patch-watch.ps1` (bootstrap + port map, 17 checks) exist; **13 Dec: BUILT** (`Runtime\tools\make-release.ps1`: tests, then the user tree with the built program and no source, `ViceCity-Portable-<v>.zip`, `ViceCity-Setup-<v>.exe` (C#, `Runtime\installers\Setup.cs`, the zip embedded, asks for administrator rights only when the folder needs them), `SHA256SUMS.txt`, all into `GitHub\Releases`, which stays local; `install.ps1`/`setup.ps1` see "no source and bin\vicecity.exe present" and install no build tools; `setup.ps1` fetches the Agility SDK and the vendors' signed DLSS/FidelityFX DLLs for the cards of the PC, signature-checked; tested by a silent install into a fresh folder: 31 s, 550 files, only the user's own game left to supply); experimental untested Linux/Mac scripts `install.sh`/`install.command` ship in `Runtime\installers`; not yet code-signed; the repository shape that ships `AI Files` (MDs, skills) and the watch tooling is DECIDED (12 Dec 2026, item 14).
11. **The launcher (user spec, 12 Dec 2026; BUILT and tested the same day, round 2 added later that day: `launcher\wizard.ps1`, 102 self-test checks, pictures in `Tests\AI\Recordings_Photos\launcher-ui`).** MAIN SCREEN: a profile drop-down (NAMES only: card, preset and mode live in the Profile Editor), a big Play button with a round clickable (i) (hover or click: in the game F10 = the game's settings menu, F3 = cycles the performance screen small, full, off; the start state is a launcher toggle), a Record toggle with its own round (i) (for the user's own tests and bug reports: saved automatically, in `Tests\User\Recordings_Photos`), a blue notice when an update is waiting. NO "Step n of 5" on the main screen. GEAR (bottom left) opens the SETTINGS screen (user, 12 Dec 2026: a page of big buttons in two columns, NOT a drop-down menu): Profile Editor (a window: create, edit, delete, import, export, explore configs), Recording settings (the scan page), Basic and Advanced performance screen ON/OFF buttons (`perf_basic` / `perf_advanced` in `config\vicecity.ini` -> `VICECITY_PERF_OVERLAY` compact / full), **Advanced settings** (every option of the game's `settings.ini` with real drop-downs, a search box and a section filter; generated from the file's own comments by `launcher\vc-advanced.ps1`; the in-game F10 keeps only frame generation, upscaling and controls, section 6), Check for updates / Update now (`launcher\vc-update.ps1`: looks at the repository ONCE when the launcher opens, in the background, never blocks, never prompts; a private repo without a signed-in GitHub account shows a grey "sign in" note), Build graphics cache (marked "recommended" after an installed update, because the update may need it), Install and build the program (marked "needed" when the update changed program code), Run the setup wizard again; a Done button returns to the main screen. IN-GAME KEYS AND OVERLAY (user, 12 Dec 2026; SOURCE CHANGED, NOT DEPLOYED, NOT GAME-TESTED: the next game test must check all of it): the backtick / tilde key (VK_OEM_3, 0xC0) opens and closes the settings screen (F10 still works as a second key, not advertised); Esc stays the game's; F3 and F9 do NOTHING now (`perf_key`, `poll_key` and the key hook in `overlay/perf.rs` are gone; the panel size is set from the settings screen through `perf::set_size`, `settings/extra.rs`); the performance panels are SOLID BLACK: `panel_opacity` defaults to 100 (was 50, which made a grey veil), the shade strength is 1.0 (was 0.9), the black colour is pure black at all four corners (was lighter at the top right), the text panel palette is black / yellow (`overlay.rs` constants); prompts show the key as ~. Tests: `cargo test --workspace` passes (26 groups, a new mouse test for the ~ key). STILL TO DO in Rust: the graphical Social Club style settings screen itself (design pictures in `Tests\AI\Recordings_Photos\ingame-ui-design`), and PAUSING the game while it is open: the title calls the real Windows time functions (no central clock to freeze), so the plan is to hold the title thread at present and keep drawing the screen over a copy of the last frame; needs game runs in a quiet window.
SETUP WIZARD, SAVES STEP (user, 12 Dec 2026): the wizard has SIX steps now (this PC, the game, graphics, YOUR SAVES (optional), recording, build). The Saves step lets the user bring an existing save along: pick a folder (a `saves` folder of another install, or any folder around it; `Find-VcSaves`), it is CHECKED first with the game's own rules (`Test-VcSaves` in `launcher\vc-saves.ps1`: container folder name = safe name + FNV-1a hash, manifest readable, newest COMPLETE version, every part present, right service configuration = this title, 256 MB quota), the report lists every save and any PROBLEM or Note, and only a passing save can be imported. Import goes to `Game\Player Data\<card>\7952987A\saves` for every ticked card (saves are per card), takes a full backup of what is there first (`saves-before-import-<time>`), asks before replacing a save that already exists (No keeps it), copies only the newest version through `v<N>.new` + one rename like the game, verifies every file by SHA-256 and re-reads the copy with the game rule. The ORIGINAL is deleted only after a second question (default No), only the containers that were imported and verified on every chosen card, never anything outside the chosen folder. Skip moves on with nothing changed. Tests: `Runtime\tools\test-saves.ps1` (40 checks, includes the real saves of this PC read-only) and the wizard self-test.
MAIN SCREEN LAYOUT (user, 12 Dec 2026, supersedes the wording about two (i) icons and the position of Play): the launcher OPENS MAXIMISED; the window is split in half: controls on the left, the game cover art (`Runtime\Icons\Game Cover.png`, made once from `Game Cover.jpeg`, which is a WebP, by ffmpeg) on the right, scaled to FILL without stretching (`Get-CoverFit`), a soft fade at the split and a dark top gradient; left column top to bottom: Profile drop-down with ONE joint round (i) beside it (explains the game keys, the launcher toggles AND recording), the Record toggle, then at the bottom left the big yellow PLAY button with the gear (Settings) right beside it; NO Close button (the title bar has one). The window corners are rounded (Windows 11 rounds them; a clipped region elsewhere); drop-downs are our own round `PillCombo` with a round dark list `PillPopup` (no white lines), text boxes have a rounded frame. The window can be minimised, MAXIMISED and restored (the 660x470 layout stays under the title bar); the window has NO Windows title bar: its own slim near-black bar (game icon at the left, thin minimise / maximise / close at the right, drag to move, double-click to maximise, resize grips on the edges, maximises to the work area; class `ChromeForm` in `wizard.ps1`), like the Social Club window; the Profile Editor has the same frame with only a close button. The two round clickable (i) icons (Play and Record) are custom-drawn circles (class `InfoDot` in `wizard.ps1`): hover shows the text, a click opens it as a message; there is NO grey help text next to the Record button any more. DARK is to become the DEFAULT theme (user, 12 Dec 2026; light only when `ui_dark = no`) in the Rockstar Social Club launcher style (section 6 rule 1): DONE for the launcher (12 Dec 2026): ONE dark theme (user: the light option is removed, no `ui_dark`), Rockstar-style palette (near black, yellow #FCAF17), pill buttons drawn by `Draw-Pill`/`Hook-Pill` and its own slim title bar (`ChromeForm`) in `wizard.ps1`. The in-game screens are NOT coded yet (section 6). Rules for any change: keep these behaviours, extend `launcher\wizard.ps1 -SelfTest`, render the page with `-Snapshot <png> -SnapshotPage <page>` (off-screen) and LOOK at it before you say it is done.
12. **Recording and tests (user, 12 Dec 2026).** One recording system for the user and the AI: `launcher\vc-record.ps1` (AGENTS.md section 6, "Recording"). The AI's test runs (`tools\run-test.ps1`) record with the SAME preset the end user would get (saved `record_*` settings, else the hardware scan) into `Tests\AI\Recordings_Photos\<step>\`; the user's go to `Tests\User\Recordings_Photos`. The scan prefers a SECOND graphics chip (another card, or built-in graphics) for the video encoder, so testing the 3050 encodes on the 1650 and the other way round; with one card only it takes a screenshot every second PLUS the game's log (the log has the numbers, the pictures show bugs; the log is copied next to them). Never hard-code a recording command in a test.
13. **Memory and the page file (12 Dec 2026).** The game asks Windows for 20-35 GB of commit; the limit is RAM + page file. On the author's PC (32 + 16 = 48 GB, other programs 17-27 GB) every in-world run hit the limit and the timings were worthless (46.7 ms to 626 ms for the same route). Rules: a run counts only when `run-test.ps1` prints `memory: commit headroom stayed above 4 GB`; the launcher recommends a page file of 64 GB minus RAM (button in the wizard System page and `launcher\set-pagefile.ps1`, needs the user's UAC click and a RESTART); before a test run close big programs (AI models such as `llama-server`, browsers) ONLY with the user's OK. The page file on the author's PC was set to 32 GB fixed on 12 Dec 2026 and takes effect after the user restarts.
14. **Repository and release decisions (user, 12 Dec 2026).** (a) **DONE 13 Dec 2026: the repository `TobyToadLive/Lowend_ViceCity` exists (PRIVATE), made through the API with the stored login; one clean first commit `1b1e90a` (619 files, authored as TobyToadLive); pre-release `v1.0.0` with the installer, the portable zip and `SHA256SUMS.txt`.** The final repository is `TobyToadLive/Lowend_ViceCity`, REMADE at the very end: the old repository is deleted first (user's explicit go), then a clean layout, several READMEs for the proper audiences (users, developers and their AI, credits), a Releases page and a contributors/credits list, built from a questionnaire with the user (README, credits from `credits.json`, commits authored as TobyToadLive). (b) `AI Files` ships IN that repository: the core MDs are the END USER'S AI programming loop, so they must stay current on the problems and where performance can be found, in a dense, tool-exact format any AI can follow to run the same test loop. Personal AI files (chats, Claude Code and OpenCode configs, logins) never ship. (c) The private repository `TobyToadLive/MD-Game` was DELETED on 12 Dec 2026 on the user's order (history kept in the bundle `<backup drive>\OpenCode_Backup\Linux  Migration\AI Files history.bundle`; the owner's backup script no longer pushes; the local `AI Files\.git` has no remote and is removed at the final step before `AI Files` goes into the project repository). (d) At that step `ignore-rules.txt`, the `push-project.ps1` guards, the AGENTS.md "What goes to which repo" paragraph and `check-mds.ps1` change TOGETHER, so `AI Files\MARKDOWNS`, `Skills` and `Tools` are tracked and chats, `.git` copies and credentials are not. DONE 13 Dec 2026: all four changed together (the allow-list is in `ignore-rules.txt`, `push-project.ps1` guard 1b scans what ships, `check-mds.ps1` check 8, AGENTS "What goes to which repo"); `AI Files\.git` was removed after a verified history bundle on the backup drive; 22 files of `AI Files` ship (the three MDs, `MCP\mcp.example.json`, `Skills\vicecity-research`, `Tools\`, the lists in `Research\`). AGENTS.md now opens with SETUP A (install every tool, skill and MCP, with a check per step) and SETUP B (the loop as a checklist). (e) Releases: Windows installer and portable zip (real), Linux and Mac installers as EXPERIMENTAL compatibility-layer installers (Wine/Proton + vkd3d-proton; Game Porting Toolkit or CrossOver), all documented in `<backup drive>\OpenCode_Backup\Linux  Migration\MARKDOWNS\Release Plan.md` (kept off the core MDs for now); open question there: ship the built program as a release asset (recommended) or build on every PC.
15. **GitHub login rule (user, 12 Dec 2026).** Git talks to GitHub only through the stored login of Git Credential Manager on THIS PC. Run `AI Files\Tools\check-git-login.ps1` first (exit 0 = signed in; 2 = not signed in; 3 = a login window is waiting). If it is NOT signed in, STOP and ASK THE USER to sign in on their own screen (`git credential-manager github login`, or push once from Git GUI/GitHub Desktop). Never loop, never try other accounts, never put a password or token anywhere. All project scripts set `GIT_TERMINAL_PROMPT=0` and `GCM_INTERACTIVE=never`: a raw `git ls-remote` or `git fetch` WITHOUT them can open a hidden login window and hang (it did on 12 Dec 2026); use the scripts or `launcher\vc-update.ps1` `Invoke-VcGit` (hard time limit, no prompt).
## 2. Where things stand (update after every loop pass)

**State 13 Dec 2026 (after release v1.0.3, head aed2d05; releases v1.0.0-v1.0.3 are separate pre-releases, never overwrite).** Done and seen: launcher gear (Home only); Basic and Advanced overlays painted to the design pictures (`overlay\painted\hud.rs`; the tester's screenshots show them in his game). Done but only unit-tested / picture-tested, NOT yet seen in the real game: the `~` screen painted on a worker thread (repaint cost 48 ms at 1080p, 87 ms at 1440p), the Controls tab (D-pad right, Look + R3 cards, Xbox outline, fixed Classic/Modern, named Custom layouts in `controls-profiles\`), the updater fix (`Get-VcGameProcess`: the launcher `ViceCity.exe` is not the game), the installer's shortcut boxes and self-closing window, Play closing the launcher, frame generation with the upscaler off (`dlss.rs with_frame_generation`; FSR frame generation starts in the log here), the High preset no longer capping streaming at 6224 MB. Tester (11 GB card, 24 threads): 29/21/17 fps at DLSS Quality, GPU 80 % busy; crashes at high-speed driving, no log yet. Vodka has no render code (trainer + natives): compare against larpcity-upstream, JustCity, Victory-Hydra, darner. v1.0.0 and v1.0.1 still have the updater bug. The forward plan is section 5 part E (the full text: `.opencode\plan\vicecity-next-steps-2026-12-13.md`, copied into the owner's personal CLAUDE.local.md on F:).
**V1 BASELINES, 12 Dec 2026 (deployed build with the new ~ screen; page file now 32 GB, commit limit 63.9 GB, every run memory-clean, no video):** RTX 3050 median **41.3 and 43.5 ms** (about 23-24 fps; 4.6 GB VRAM); GTX 1650 median **75.2 and 92.9 ms** (11-13 fps; 3.2 GB VRAM; pool lowered 3977 to 1672 MB; refusals of streaming requests 3.5 M and 107 M a minute: the two runs differ a lot, so judge a change on the 1650 by both runs). Logs in Tests\AI\Logs_Notes\v1-baselines.txt, run folders Tests\AI\Recordings_Photos\v1_*. These are the numbers every pipeline addition below must beat on its own run.

Last measured 12-11 on the recorded route (before the rename and the folder move):

| | RTX 3050 | GTX 1650 |
|---|---|---|
| Median frame | 45-47 ms (22 fps) | 91-95 ms (11 fps) |
| Picture | correct, full-quality textures | correct, no ray-traced shadows/bounce (darker) |
| Streaming pool | the game's full 3977 MB, overflow textures in PC memory | half of card (~1.7 GB), still refuses loads |
| Card memory | 4.9 / 5.0 GB | 3.4 / 3.3 GB (over budget) |
| Untranslatable programs | 0 | 5 (`002e93a6cc2aa355 07c93bfb77fecebb 0e64f14fae060d04 96ccb14ef981fd85 dbdbf36298727135`) |

**Since then (12-11 evening), verified by build + tests + dry runs, NOT yet by a gameplay run:** the project was
renamed to ViceCity and moved to the new layout (section 7); the game window is now called "ViceCity" with the cover
icon (the user confirmed icons and name); `launcher\play.ps1` has a profile screen (`Data\profiles.json`); `ViceCity.exe` in the
workspace root is the double-click launcher; `push-project.ps1` has a test gate; chats are backed up every 3 hours
(the owner's own backup script, not in the repository); `AI Files` holds MARKDOWNS, Skills, MCP, Tools, Research; `GitHub` holds the reference repos only (`Repos\`).
`cargo test --workspace` (26 groups) and the release build pass. **First loop task: V1 (section 5): when the user says the
caches are rebuilt, run `tools\run-test.ps1` on both cards and confirm the numbers above still hold.**

**Research found 12-11 (see section 5a):** upstream LarpCity's shader clean-up pass `opt.rs` is 9,598 lines, ours 2,013: we lack
most of it (dead-code removal, constant folding, common-subexpression reuse, CFG simplification). That is the biggest
untried lever for the heaviest passes (R4) and for shader compile cost.

Measured and NOT worth repeating: 720p output (-10% only); lowering title quality settings (~1 ms);
64-wide-thread emulation (few wave ops); lock-free refusal of streaming requests; geometry in PC memory on
the 1650 (2x slower); capping memory copies (they are GPU-written). The 3050 runs at full clocks, 100% busy
at its 70 W limit. Profile (graphics queue 38 ms): ~1,500 kinds of work, none over 1.4 ms, ~9 ms of gaps
between GPU lists (part is profiler overhead).

## 3. THE DEVELOPMENT LOOP (follow exactly, forever, until section 1 holds)

```
 CODE  ->  TEST  ->  DEBUG  ->  RESEARCH/DOWNLOAD  ->  UPDATE MDs  ->  GIT PUSH (only if a clear improvement)  ->  back to CODE
```

**MORNING (first thing in every session, before CODE)** - run `AI Files\Tools\patch-watch.ps1`. It downloads only NEW upstream patches (never whole repos) and lists them as `pending` in `AI Files\Research\Patches\patches.txt`. Read each pending patch fully, remember what it does, and during the loop decide keep (useful to our Low/Mid/High, AMD/NVIDIA/Intel/Mac pipeline: use it) or remove; record it with `patch-watch.ps1 -Review <repo> -Verdict keep|remove -Note "why"`. Details: AGENTS.md section 8.

**CODE** - take the top unchecked item of section 5. Smallest change that can win, behind an env switch or
a measurable A/B. Edit with `edit`/`write`; never paste code into chat. Never `git checkout` a file to undo
your own edit (the tree has uncommitted work); reverse by hand. `cargo fmt`.

**TEST** - in order, stop at the first failure:
1. `cargo test -p <crate>` for the crate touched, then `cargo build --release -p vicecity --features "hwrt subrender"`.
2. Run the route recorded, ONE game at a time: `tools\run-test.ps1 -Name <step> [-Gpu 1] [-Extra "-Exe <path> -Set \"A=1;B=2\""]`
   (3050 default, 1650 with `-Gpu 1`; <= 3 minutes; after a translator change a card needs 1-2 extra runs). The run is recorded with the SAME recording preset the end user has (the launcher's Recording page = `record_*` in `config\vicecity.ini`; when the user has none, the hardware scan of `launcher\vc-record.ps1` picks it: video on the other card's chip, or screenshots on a weak PC) and the recording goes to `Tests\AI\Recordings_Photos\<step>\` (the user's own recordings go to `Tests\User\Recordings_Photos`). Never hard-code a recording command in a test: use `vc-record.ps1`.
3. Read the printed summary (median ms, VRAM, refusals, crash) and look at
   `Tests\AI\Recordings_Photos\<step>\sheet.png` (whole run, boot to close). Judge with the section 1
   quality checklist against the previous run.
4. Win = lower median AND picture not worse. Anything else: revert by hand.

**DEBUG** - only if TEST failed or the picture changed: read `Tests\AI\Logs_Notes\<step>.log` (grep
hints in section 4), fix, back to TEST. Never leave a broken build in `bin\vicecity.exe`; deploy only a
tested build (`Copy-Item target\release\vicecity.exe bin\vicecity.exe`, game closed).

**RESEARCH / DOWNLOAD** - the step that keeps us from reinventing solved problems. Do it (a) BEFORE starting any item of
section 5a, (b) when two passes in a row did not win, (c) when a crash or glitch has no known cause, (d) once a day for upstream.
How, in order: 1. `AI Files\Tools\index-site.ps1 -Find <word>` and `grep` over `GitHub` for the word (section 5a lists the files).
2. Not there: `websearch` the problem, `webfetch` the best page, then `AI Files\Tools\index-site.ps1 -Add <url> -Note "why" -Save` so the
next agent finds it offline. 3. A whole project is worth reading: `AI Files\Tools\pull-repo.ps1 -Url <git url> -Group "<Group>" -Why "what to learn"`
(shallow clone into `GitHub\Repos\<group>\<name>`, indexed). 4. Write what you learned (file, function, idea, verdict) into the right row of
section 5a and, if it changes the plan, into LOG.md. Upstream files must go through `tools\rename-upstream-files.ps1` on a COPY before
use (never edit `GitHub` in place; it is reference material).
**Stuck rule:** three failed passes on one item = mark it BLOCKED in section 5 with the evidence (numbers, log lines), do the
research step once more, then take the next item. Never loop silently on the same idea.

**UPDATE MDs** - record the pass, win or lose, only in files it touches:

| What changed | Update |
|---|---|
| result, measurement, decision, checkbox | `Plan.md` sections 2 and 5 (and the handoff, section 10) |
| a pass worth a record (what, why, evidence) | `LOG.md` via `tools\add-log-entry.ps1 -Add` (continuous, oldest first, clears itself after 200,000 chars) |
| build/test command, env var, folder layout, crate layout, rule | `AGENTS.md` |
| nothing else | nothing; do not touch unrelated MDs |

Keep entries short and factual. Delete obsolete lines instead of piling up history.

**GIT PUSH** - only for a **clear improvement in some form**, not merely because nothing got worse: measurably
faster (median or p95), a visible quality gain, a fixed crash or glitch, a new working feature, a finished
cleanup (F10, folders) or a needed upstream port. TEST passed, picture not worse. No improvement, a failed or
reverted experiment, or only notes = no push (small steps may be pushed together once they add up).
`powershell -File AI Files\Tools\push-project.ps1 -Push "what improved, with the number"` (section 4a). The script itself enforces the loop at push time: structure/forbidden-content guards, and a TEST GATE (when program code changed, `cargo test --workspace` must pass or the push is refused; `SKIP_TEST_GATE=1` only for emergencies). The run of the plan ends every cycle with this call; nothing is pushed on a timer.
**Never pushed, ever:** any `.md` file except the three core MDs in `AI Files\MARKDOWNS` (and `SKILL.md` of our own skills), AI-tool folders (`.kilo .claude .agents .opencode .cursor ...`), chat logs or transcripts, binaries (except `ViceCity.exe`), game files, caches, logs, videos, `AI Files\.git`, saved third-party pages, downloaded patches, the game manifest and anything with a secret, a profile path or an e-mail address. `AI Files\Tools\ignore-rules.txt` and `push-project.ps1` both enforce it (AGENTS.md "What goes to which repo"). `GitHub`, `Game`, test contents, Caches and Data stay on this PC.
Once a day and after any upstream release: `push-project.ps1 -Upstream` (section 8).

**Keep the MDs current AS YOU WORK (the user had to remind about this many times):** after EVERY finished step, not at the end of a task: `tools\add-log-entry.ps1 -Add "what, why, result"` for LOG.md, and Plan.md / AGENTS.md whenever a path, a tool, a rule or the state changed. A task is not finished until the three MDs say what is true now.

**Every pass also:** never close `herdr-app`; stop only `vicecity`, `vicecity-x`, `vicecity-diag`; tests <= 3
minutes; do not close or minimise other apps (Wallpaper Engine, browsers, LM Studio use ~1 GB of the 3050).

## 4. Tools: what to use, where, exactly how

No MCP servers beyond the host's own tool set. **The full how-to for every tool is in `AGENTS.md` section 6**; this table says which tool belongs to which stage. Paths: `<repo>` = `<ROOT>\Runtime`;
every shell call must start with `Set-Location <repo>` (the shell's default folder is not the repo).

| Stage | Tool | Exact use |
|---|---|---|
| find code | `grep` (pattern, `path`, `include`), `glob` | e.g. `grep "fn may_grow" crates/` before reading anything large |
| read | `read` with `offset`/`limit` | PNG contact sheets are read with `read` too |
| edit code | `edit` (exact text), `write` (new file) | Rust sources are CRLF; for multi-line edits use a PowerShell helper that normalises `\r\n` to `\n`, replaces, writes back. In PowerShell strings use ` `n `, never `\n` |
| build/test | `shell` (PowerShell) | `cargo fmt`; `cargo test -p vicecity-gpu`; `cargo test --workspace` before deploy; `cargo build --release -p vicecity --features "hwrt subrender"`; profiler build `cargo build --profile diag ...` then copy `source\target\diag\vicecity.exe` to `bin\vicecity-diag.exe` |
| run + watch the game | `tools\run-test.ps1` + `tools\send-input.ps1` | launches via `launcher\start-game.ps1`, skips cutscenes, walks the same route, records boot-to-close with `ffmpeg` (encoded on the card NOT under test), prints the summary, writes `Tests\AI\Recordings_Photos\<name>\{video.mkv,play.log,sheet.png}` and `Tests\AI\Logs_Notes\<name>.log`; `-NoVideo` for pure timing |
| compare frames | `ffmpeg` | `ffmpeg -ss <s> -i video.mkv -frames:v 1 -vf scale=640:360 -y c1.png`, then `hstack`/`vstack` into ONE image. Always write a NEW file name (the viewer caches by path) |
| profile | `bin\vicecity-diag.exe`, `-Extra "-Exe <diag> -Profile"` | log line "the card's time by what ran" = ms per pass |
| memory account | temporary build logging `hostmem` at INFO | restore the source afterwards (LOG.md 12-11 06:00 pattern) |
| shader dumps | `-Set VICECITY_SHADER_SAVE=<dir>`, then `dxc -dumpbin <f>.dxil` | `dxc` = `C:\Program Files (x86)\Windows Kits\10\bin\10.0.26100.0\x64\dxc.exe` |
| "does this pipeline build on card N" | `tools\psoharness` | `psoharness.exe <adapter> <folder of NAME.dxil + NAME.rs>`; dump a failing pair with a temporary `XDUMP` patch in `pipeline/host.rs` |
| cards | `bin\vicecity.exe adapters` | index, name, vendor, MB in the order `-AdapterIndex` counts; `nvidia-smi -i 0 --query-gpu=pstate,clocks.gr,power.draw -l 5` for clocks |
| push / fetch | `AI Files\Tools\push-project.ps1` | `-Push "msg"` after a clear improvement; `-Fresh "msg"` clean-slate history (only when the user asks); `-Upstream` lists new LarpCity commits |
| log | `tools\add-log-entry.ps1 -Add "text"` | appends a dated entry to LOG.md (continuous); `-Check` shows size |
| where the game points | `launcher\start-game.ps1 -DryRun`, `bin\vicecity.exe config` | prints program, game, cache, saves, DLSS/FSR paths and whether they exist; starts nothing |
| game files in place | `launcher\check-game.ps1 [-Check] [-WriteLayout] [-ForceDelete] [-Source dir]` | runs before every launch from `play.ps1`; compares `Game\` with `config\game-layout.txt` (size + path of each of the 109 game files). RULES in order: R1 right size at the right place = untouched. R2 missing from its place but same name+size elsewhere in `Game\` = MOVED into place. R3 in place with the WRONG size and a good file exists elsewhere in `Game\` = the bad file is DELETED and the good one moved over it (an overwrite on purpose: keeping a bad file leaves the game broken). R4 missing or wrong and no good copy in `Game\`, but a source folder is set (`-Source` or first line of `config\vicecity.ini`, here the read-only master `<backup drive>\AGT 6 MASTER GAME FILES`, only ever READ) = COPIED from the source, size verified. R5 still missing/wrong = reported by name, exit code 1. R6 UNUSED files (not in the layout) = DELETED, each logged with its size, empty folders removed; only when `game_scarlett_master.exe` has the layout's size (same game version) AND the unused set is at most 50 files and 10 GB (otherwise nothing is deleted and `-ForceDelete` is needed). `-Check` reports all of it and changes nothing. Log: `logs\game-repair.log`. `-WriteLayout` after a game update. |
| start the game | `ViceCity.exe`, `launcher\play.ps1 -Mode S -Card 1` | the one launcher (profile screen: saved Series S/X + card profiles; add/delete/launch; first run asks S/X and the card) |
| rename upstream files | `tools\rename-upstream-files.ps1 -Path <folder>` | converts LARP/Larp/larp/Victory names (content and file names) to ViceCity, keeps LarpCity credit; run it on ANY upstream file before comparing or porting |
| pull a repo | `AI Files\Tools\pull-repo.ps1 -Url <git url> -Group "<Group>" -Why "what to learn" [-Name n] [-Full]` | shallow clone into `GitHub\Repos\<group>\<name>` (groups: LarpCity, Translators and Emulators, D3D12 Reference, Game Tools, Source Repos, Other), one line in `AI Files\Research\Repo lists\repos.txt` (date, name, group, url, commit, why). `-List` shows the index, `-Update <name>` refreshes one |
| index a website | `AI Files\Tools\index-site.ps1 -Add <url> -Note "why" [-Save]` | one line in `AI Files\Research\websites.txt`; `-Save` stores the page text in `AI Files\Research\Saved web pages\`; `-Find <word>` searches index and saved pages; `-Check` tests which links still answer; `-List` |
| read pulled code | `grep` (set `path` to `GitHub\Repos\<group>\<name>`), `read` with offset/limit, `glob` | upstream copies use `larp-*` names: grep for `larp` not `vicecity` there. Big files: grep first, then read 60 lines around the hit |
| online | `websearch` (find pages), `webfetch` (read one: `format` markdown/text) | after a useful page: `index-site.ps1 -Add ... -Save`. Cite the URL in LOG.md when it changed a decision |
| chats and skills | the owner's own backup script (not in the repository); skills in `AI Files\Skills` | AGENTS.md section 0 |
| back up AI Files | the owner's own backup script (not in the repository) | copies the chats to F: (the push of `AI Files` to MD-Game is switched off: repo deleted 12 Dec 2026); runs after each chat backup; run it by hand after a big doc change |
| big "where is X" | `subagent` (explore) | give it full context; it starts empty |
| ask the user | `question` | only for a decision that changes the picture, or permission (soak run, visual cuts) |

Log cheat-sheet (strip ANSI with `-replace '\x1b\[[0-9;]*m',''`): `ms/frame (` frame line (draws, dropped work);
`own in use` VRAM vs budget; `host pipeline: refused` a pipeline the driver rejected; `does not translate`
a shader the translator can't do; `refusals of` streaming refusals; `unhandled exception` crash with module+offset.

### 4a. Specific situations already solved (read before improvising)

**GitHub.** Private repo `https://github.com/TobyToadLive/Lowend_ViceCity`, branch `main`. THE GIT ROOT IS `Lowend_ViceCity` (the whole workspace); what is pushed is code, scripts, README and `Game` (one text file), `Tests` (one text file), `ViceCity.exe`; the whole `GitHub` folder (rules, scripts, pulled repos), `AI Files`, game files, test contents, Caches, Data, bin, logs never are (the repo page shows: Game, Runtime, Tests, README.txt, ViceCity.exe). The program folder `Runtime` is a normal subfolder (old mirror backup: `tools\work\archive\lowend-vicecity-2026-11-27\repo.git`). Remotes:
`origin` = that repo, `upstream` = `https://git.larpcity.xyz/larpcity/larp.git` (read only). (A second repo, MD-Game, held `AI Files`; it was deleted on 12 Dec 2026.)
- Account: always **TobyToadLive** (the user says "TubbyTub Live"). The other account on the PC,
  `bb5760057-maker`, is NOT ours. `gh` is not logged in and need not be.
- Push and fetch ONLY through `AI Files\Tools\push-project.ps1` (takes the stored TobyToadLive login from Git Credential
  Manager, sends it as a one-off header). If a Windows window "Select an account" ever appears from a plain
  `git push`: click **TobyToadLive**, then **Continue** (not "Add a new account").
- **No git files scattered about:** there is no `.gitignore`, `.gitkeep`, `.gitattributes` or `.github` in the project. The ignore rules are
  `AI Files\Tools\ignore-rules.txt` (git is pointed at it: `git config core.excludesFile`, done by `launcher\setup.ps1` and by every
  `push-project.ps1` run); the empty folders every PC needs are listed in `AI Files\Tools\empty-folders.txt` (setup and `push-project.ps1` create them).
- **Guards in `push-project.ps1`** (refuse and unstage if any fails): nothing under `Game/` or `Tests/` except their one text file each, nothing under `AI Files/` or `GitHub/`, nothing under the program's `Caches Data bin logs Icons source/target`; no binary/`.md`/AI-folder/chat-log files; no stray `.gitignore/.gitkeep/.gitattributes/.github`; required paths exist (`README.txt`, `README FILES/{README - Players,README - Developers,Credits}.txt`, `ViceCity.exe`, `Game/START HERE.txt`, `Tests/About the test folders.txt`, and under `Runtime`: `launcher/{setup,play,start-game,check-game,vc-config}.ps1 source/{Cargo.toml rust-toolchain.toml LICENSE apps crates shaders locales} presets config/game-layout.txt tools/add-log-entry.ps1`); one README only; <= 25 deletions at once (`ALLOW_BIG_DELETE=1`); no `C:\Users\...` in the README or `launcher\`; `.exe` only as `ViceCity.exe`; `cargo metadata` works; the TEST GATE. `-Check` runs all guards and pushes nothing.
- (12 Dec 2026: the readmes now live in `README FILES\`, the root `README.txt` is only a pointer; the line below describes the player README.) One user-facing readme (`Lowend_ViceCity\README.txt`) (setup, folders, launch, troubleshooting; nothing about AI or
  this plan) and `launcher\setup.ps1` (makes folders, points git at the rules, checks tools, records the game folder, fetches the Agility SDK,
  builds, copies shaders, builds ViceCity.exe; `-Check` only reports). Keep both current when folders, flags or files change.
- History is ONE clean commit chain with no `.md`; never force-push over work that is not ours. Our history and
  upstream's are unrelated: never `git merge upstream/main`; compare and port by file.
**Game window / input.** Keys only reach the game when it is the foreground window (`input.ps1` `Focus`;
"skippedKeys" in the summary counts misses). Holding Enter or X ~3 s skips one cutscene. A click while the
game is in front is an in-game action, so `Focus` clicks only when the game was NOT in front.

**Recording.** `run.ps1` records the game's monitor area only, mouse hidden, encoded on the OTHER card.

**Shaders on the 1650.** A pipeline refused with E_INVALIDARG: test it alone with `tools\psoharness`;
`dxc -dumpbin` the DXIL and read the "requires" lines ("Raytracing tier 1.1" means the translator declared
ray tracing on a card without it; the fix is in section 2/LOG 12-11 07:20).

**Windows quirks that bit us.** PowerShell `-replace` is case-insensitive (`-creplace` for identifiers);
`$f` and `$F` are the same variable; `"$name:"` needs `"${name}:"`; `"\n"` is a literal backslash-n in a
double-quoted string; Rust files in the working copy are CRLF; a new build makes a card recompile ~83k pipelines
(the pipeline and shader caches are keyed to the exact translator build, so ANY source change, a rename included, makes old entries unusable; run `launcher\start-game.ps1 -SeriesS [-AdapterIndex 1] -Warmup` once per card to rebuild them in 10-30 minutes with no game; not a hang); cargo bakes the repo's absolute path into build scripts: after MOVING the repo
run `cargo clean`.

## 5. Work list (top unchecked item is next; check off with evidence)

### 0. Verify the rename and move (do first)
- [ ] **V1** (the user will rebuild the caches themselves; do NOT build or warm up caches unasked) when told they are ready, (`-Warmup`, section 4a), then `tools\run-test.ps1 -Name v1_3050` and `-Name v1_1650 -Gpu 1` (1-2 runs each): both launch, caches land in
      `Caches\Nvidia 3050` / `Caches\Nvidia 1650`, saves in `Game\Player Data\<card>`, numbers match section 2, no crash.
      Check `grep -ri "larp" ` over `bin\shader-replace` for stale names; settings files from before the rename
      (`victory-settings.txt`) are not migrated, only `settings.ini` is.

### A. Frame time (3050 first, then 1650)   (details, files and references for every item: section 5a)
- [ ] **P0 shader optimiser port** (5a row P0): upstream `opt.rs` 9,598 lines vs ours 2,013. Port pass by pass (DEAD, FOLD, REUSE, CFG simplify); biggest untried lever for R4. Do this BEFORE R1.
- [ ] **R1 gaps between lists** (~9 ms/frame in the profile: 4.2 submission not yet sent, 3.6 behind a copy-queue
      wait, 1.8 after texture uploads, 1.1 after mip copies). Re-measure each WITHOUT the profiler, then submit
      earlier or in larger batches, take upload/mip-copy waits off the graphics critical path, cut fence waits.
      Files: `queue.rs queues.rs list.rs host.rs texevents.rs mips.rs`.
- [ ] **R2 true async compute queue** (~3 ms): COMPUTE-type host queue, lists, preludes, states; flag-gated;
      `subrender` patches async compute off now (`apps/vicecity/src/subrender.rs`).
- [ ] **R3 per-frame traffic:** object texture uploads 0.8 ms, mip handle copies 0.9, depth twins 0.84, RT
      structure builds 0.78: skip unchanged, batch, cheaper twins.
- [ ] **R4 heaviest passes** (ms/frame): pixel `7c649c42..` 1.4, mesh+pixel `7d85c9ca..` 1.3, `0612ced7..` 0.96,
      compute `5a51983c..` 0.9, `f8425d3c..` 0.8, `a53a7977..` 0.5. Dump, find redundant loads/address maths,
      fix in `vicecity-shader` or in `shaders/replace` HLSL; reference-image check each.
- [ ] **R5 draw overhead** (4,000-5,600 draws): redundant binds, root-signature/descriptor churn, pipeline switches.
- [ ] **R6 DLSS and layer passes** (DLSS 1.1 ms, sharpen, HUD, depth twins).
- [ ] **R7 1650:** memory over budget (copies of GPU-owned memory ~675 MB, alias pool ~480, upload rings), the 5
      untranslatable programs, a pool bigger than half the card.
- [ ] **R8 CPU:** 7-8 cores busy, ~80 M refused streaming requests a minute (back off).
- [ ] **R9 visible cuts only as a last resort**, with the user's OK, each listed with its look first.

### B. Quality (must hold while A changes things)
- [ ] **Q1** 1650 full-size texture pool without the PC-memory geometry cost (start from R7).
- [ ] **Q2** upscaler: DLSS ultra-performance is 640x360 internal; re-measure performance mode (+6 ms, only slightly better).
- [ ] **Q3** glitch hunt on the sheet: hair/edge shimmer, glass smear, white arms (probably a white undershirt, confirm),
      missing draws in the first minute while pipelines compile.

### C. Stability
- [ ] **S1** root-cause the pool-full crash (`int3` at `title+0x2279daa`). [ ] **S2** soak run (user's OK first), each card.

### D. Housekeeping
- [ ] **F10** menu rework (section 6). [ ] **U1/U2** upstream evaluation and port (section 8).
- [x] `Lowend_ViceCity\Recomp Runtimes Git` deleted (12-11); `Lowend_ViceCity` holds only Game, MARKDOWNS, Runtime.

### U. UNIFICATION MANDATE (user, 13 Dec 2026 06:14; deadline 18:14 = 12 hours; NO PUSH until it is all done, then ONE push)
Goal: ViceCity becomes the unified best of THREE worlds (the user's repo + MorizBrasco/amer v5.2.4, which runs on the user's PC + skuza-oss/vodka v0.7.0; also flirsys/larp-fox v4.0 which AMER credits): runtime, shaders, launcher, in-game menu, every feature tested. All three are GPL-3.0 (fine for our GPL-3.0-or-later project; keep their credits in CREDITS and the licence files). NOTE: "vodka" = skuza-oss/vodka (a runtime fork). The earlier `gta6master-vodka` repo is a trainer/natives table and is NOT what the user meant (my 12-13 Dec claim "vodka has no render code" was about the wrong repo).
Sources (pulled into GitHub\Repos\2 Xbox Series ports\): `amer` (16 commits, base = upstream a5d03aaf of 9 Dec, C# launcher LarpUniversalLauncher.cs 4,343 lines, 146 zero-spill shaders, ports of vodka v0.6.0-0.6.2), `vodka-runtime` (183 commits, base ~6ad6d877 of 5 Dec, Tauri launcher, ultrawide crate, opus, libdeflate, CHANGELOG.md), `larp-fox` (853 commits, base ~f13fbbd0 of 8 Dec, LARP-FOX-CHANGES.md: CPU prep 13.8 -> 2.5 ms, BAR1 GPU_UPLOAD, async DLSS-G, DXCache trimmer, crowd/traffic sliders), `larpcity-upstream` (current 0e8a70c, patch watch). Safety review of the AMER release done 13 Dec (Defender clean; launcher talks only to api.github.com and pinned NVIDIA/AMD/Streamline URLs with SHA-256 checks; writes only UserGpuPreferences and the pagefile on request; nothing persists at startup).
Method: `tools\fork-merge.ps1` exports upstream-at-base and the fork, runs `rename-upstream-files.ps1` on both, and does a per-file 3-WAY merge (`git merge-file ours base fork`) onto `Runtime\source`: clean files are written, new files copied, conflicts resolved by hand. Measured 13 Dec: AMER 114 clean / 91 new / 95 conflicted files (139 hunks; opt.rs 20, lower.rs 15); fox 94 / 46 / 101 (117 hunks); vodka 34 / 134 / 216 (1,991 hunks, 1,830 of them hand-written shader replacements = choose one version per shader, never text-merge). Work happens on the local branch `unify` (commits are local; no push).
Order: U1 fork-merge tool + baseline numbers (ours and AMER on the same route, both cards). U2 merge AMER (runtime, shader crate, formats, hle, app; then its shaders). U3 merge fox. U4 merge vodka (new crates ultrawide/deflate/opus, hle, gpu). U5 shaders: per hash keep the version that is proven (AMER zero-spill set first, then fox/vodka-only shaders; reference-image check; none that regress a card). U6 after EACH merge: cargo build + cargo test --workspace, rebuild pipeline caches (the translator changed: 10-30 min per card), run both cards on the scripted route, compare ms/frame, VRAM, picture; keep only what holds. U7 launcher: take every feature of AmerLauncher (DLSS/FSR downloader with SHA-256, shader-heap fix, pagefile fix, one-click updater, compile shaders, warm-manifest sync, clear shader cache, RTX auto-tuning, high-performance GPU, temporary 60 Hz, restore settings backup, save import, logs tab) and of vodka''s launcher into `wizard.ps1`, test every button. U8 in-game menu: compare AMER''s and vodka''s menus with ours, add every missing option, keep ours the cleanest. U9 docs/credits/version, full tests, ONE push, then ask about the release.
Status 13 Dec 06:40: sources pulled, AMER release safety-reviewed and downloaded, AMER warmup (its own cache, C:\amer-test) running, merge analysis done (above). Everything else open.
Status 13 Dec 16:05: PUSHED as one commit, main 98287ae (squash of branch `unify`; the branch stays local for reference). Everything below was true at the push. DONE and tested: U2 AMER v5.2.4 runtime merged (compiles, 32 test groups pass); U7a launcher (Tools and Launch options pages, `vc-tools.ps1`, pinned-hash upscaler downloader, AMER's launch recipe, runtime choice; test-tools, test-launcher, test-update and the wizard self-test pass); ports from larp-fox (crowd/traffic sliders, weather, cull-first, mip bias); the four things the merge had dropped are back (adapter pick, Caches/Data policy, no-ray-query variants plus structure bypass, PC-memory overflow pools of the texture allocator); `tools\lost-in-merge.ps1`. MEASURED (idle scene, DLSS/FSR 0.5, 1080p): RTX 3050 old 55.4 ms, unified 43.7-44.2 ms (AMER 42-44); 2560x1080 51.5 ms; route median 47.7 ms; FSR frame generation and the overlay work; menu and Controls tab work. GTX 1650 Low preset: legacy 117-118 ms stable; unified 87 ms when it runs but the GPU device is removed in 17 of 20 runs (not the env recipe, not HOST_FLOAT, not the replacements, not the texture detail; the AMER core has no working no-DXR path; the translator-level query skip hangs it too). DECISION: a card without ray tracing runs `bin\legacy` (the pre-merge build, shipped in the release, kept out of git), everything else the unified runtime; config `runtime = auto|unified|legacy`. Deployed to `Runtime\bin` (unified) and `Runtime\bin\legacy`; warm caches put in `Game\Caches` (the old ones renamed, not deleted). The runtime now appends the options a newer program has to an older settings.ini (dd_missing), so crowd and traffic density show in the launcher's Advanced page of an existing install. Crowd/traffic: the hooks install without a warning; their effect in a crowded street is not yet seen (the test route has few pedestrians). NOT PORTED on purpose: vodka ultrawide, first-person FOV, screen-effect switches, XeSS, ray reconstruction, frame warp, GPU detile, fox mouse hook. OPEN: the 1650 hang in the unified runtime (root cause unknown; AMER's own binary on the 1650 not tried), auto texture band for 4 GB cards, E4 rest (rename, new/delete custom profile by pad), E7 crash report, v1.0.4 (ask first).
### E. Forward plan 13 Dec 2026 (do in order; each phase ends with fmt, tests, check-mds, Plan/AGENTS/LOG, push-project)
- [x] **E1** (13 Dec) run-test.ps1 / send-input.ps1 send no key or click unless the game window is foreground (Focus clicks only after Windows really brought it forward; 3 refusals in a row abort the run with a message); `-NoInput [-Seconds n]` = no input at all, log + `window-30/60/90.png` by PrintWindow. Evidence: a run with another window in front sent nothing and printed ABORTED (skippedKeys=6); a -NoInput run wrote three real window pictures (the title screen) and left no game process. NOTE: a game started through the 8.3 short path runs as `VICECI~1` and is invisible to Get-Process vicecity-x: pass `-Extra '-Exe "<full path>"'` (quoted) instead.
- [~] **E2** verify in the real game. DONE 13 Dec with the game's own pad script (no focus, no keys; `run-test.ps1` now plays `VICECITY_INPUT_SCRIPT` built by `tools\route-script.ps1`; `-Menu` = settings screen through the pad, `-Shots 80,90` = short run with window pictures; `-TestSet "VICECITY_X=v"` passes settings through start-game -Set because start-game deletes every VICECITY_* variable): both overlays seen in the world and matching the designs (`Tests\AI\Recordings_Photos\e2-overlay-full|compact`); frame generation seen working (Advanced panel "Frame generation FSR x2", pill "16 fps, 32 shown"); the `~` screen opened from the pad chord (View+Menu); Classic is locked ("Classic is a fixed layout. Choose Custom to make your own."); frame times with the menu open hold the 30 fps limiter (33.3 ms) so the menu does not hitch the game. STILL OPEN: Custom New/Next/Delete in the game (the pad cannot reach the profile bar until E4), Play closes the launcher (real click).
- [ ] **E3** updater and installer end to end: silent 1.0.2 install, real Update to 1.0.3, data survives, ViceCity.exe stub vs wizard pid, Setup over an install, drive the Setup window.
- [ ] **E4** Controls gaps: pad/keyboard access to the Custom bar, rename, lock Classic/Modern in the classic panel, share.rs, pad drawing at 16:9, 16:10, 21:9.
- [ ] **E5** overlay polish: Basic pill, dead background options, Advanced value columns, frame generation help text.
- [ ] **E6** audit numbers tuned to the 3050/1650 for an 11 GB / 24-thread card (cardmem margins, small_card, presets, suggestion thresholds).
- [ ] **E7** crash report into `Runtime\logs\crash`, fast-driving repro on both cards, the tester's play.log when it arrives.
- [ ] **E8** performance: uncapped baseline per card, CPU vs GPU, top-10 costs; compare only those against larpcity-upstream, JustCity, Victory-Hydra, darner; one port at a time with an A/B run; this joins P0 and R1-R8 above.
- [ ] **E10** (user idea, 13 Dec 2026, a NOTE to consider, not yet an instruction): every build hands all instructions from the CPU to the GPU as if it were one APU. Could graphics work go only to the GPU and compute work only to the CPU, or (as a quick test) could the order be flipped, work reaching the GPU first and then the CPU? Research first: what the title's own CPU/GPU split is (console APU: compute shaders and ray tracing already run on the GPU; the CPU only records and submits), how much of the frame is CPU-bound (host.rs submit, copies, shader translation) versus GPU-bound (measured: GPU about 80 percent busy on the tester's card), and which compute passes could run on CPU threads at all (culling, skinning). Report with numbers before any change; one A/B at a time.
- [ ] **E9** ask the user, then v1.0.4 as a NEW release (+ Mac workflow), and with a yes the updater-bug warning on the v1.0.0/v1.0.1 pages.
## 5a. Pipeline rework: where to look and what to try (research-driven; use it with the RESEARCH step)

Reference material, all in `<ROOT>\GitHub` (index: `AI Files\Research\Repo lists\repos.txt`, `AI Files\Research\websites.txt`; start with `AI Files\Research\Read me first.txt`):
`larpcity-upstream` (our base, rc.4, names still `larp-*`), `vkd3d-proton` (D3D12 on Vulkan), `gta6master-vodka` (title knowledge), `dxvk`, `xenia-canary` (Xbox 360
emulator: console GPU to PC), `D3D12MemoryAllocator`, `DirectX-Specs` (`d3d\D3D12EnhancedBarriers.md`, `D3D12GPUUploadHeaps.md`,
`WorkGraphs.md`), plus saved pages (NVIDIA "Advanced API Performance" series, Microsoft D3D12 guide, AMD RDNA guide, DXC wiki).
Our hot files (all in `Runtime\crates`): `vicecity-gpu\src\{queue,queues,list,host,draw,texevents,mips,
pager,cardmem,texheap}.rs`, `vicecity-shader\src\emit\{mod,shader,rayquery}.rs`, `vicecity-gpu\d3d12ma\shim.cpp`.

For each row: do RESEARCH (read the references), make the smallest change behind an env switch, TEST on the 3050 then the
1650, keep it only if median drops AND the picture is not worse (section 3). Measure BEFORE, with `tools\run-test.ps1 -NoVideo`.

| ID | Problem (measured) | Read first | Idea to try | Verify |
|---|---|---|---|---|
| P0 | **PROGRESS 12-11: steps 1-3 DONE (source only, not deployed): (1) upstream's uniform/non-uniform heap-index guard in `opt.rs` merge (AMD amdxc64 crash safety, 3 tests); (2) rawBufferLoad width reuse (a narrower load reuses a wider one of the same place); (3) `canonical_cmp` (flipped compares are one value; branch facts too); tests fail without each. Still to port, one at a time: HOIST (bit 128, opt-in, needs a game A/B), GUARDED (bit 512, opt-in). The guard changes translations, so it ships with the next deliberate rebuild (the user rebuilds the caches).** Heaviest passes (R4): ~1,500 kinds of work, none over 1.4 ms; slow shaders cost every card. Our shader clean-up `crates/vicecity-shader/src/emit/bitcode/opt.rs` is 2,013 lines; upstream's is 9,598 | `GitHub\Repos\1 LarpCity (the base)\larpcity-upstream\crates\larp-shader\src\emit\bitcode\opt.rs` (header lists passes DEAD, FOLD, REUSE, ...; read the first 120 lines), `...\bitcode.rs` line ~2110 (CFG simplify) | copy upstream `opt.rs` + its tests to `tools\work\converted\`, run `tools\rename-upstream-files.ps1 -Path` on it, diff against ours, port ONE pass at a time (DEAD first: exact, cheapest) | `cargo test -p vicecity-shader`, then run route; compare shader dump sizes (`VICECITY_SHADER_SAVE`) and median ms; picture identical |
| P1 | Gaps between GPU lists ~9 ms/frame (R1): 4.2 submission not yet sent, 3.6 behind copy-queue waits, 1.8 after uploads | saved page `developer-nvidia-com-blog-advanced-api-performance-command-buffers.txt` (5-10 ExecuteCommandLists per frame; the OS needs 50-80 microseconds between submits), `...-synchronization.txt`; `vkd3d-proton\libs\vkd3d\command.c` (batching of barriers/transfers near lines 54-83); upstream `tools\queue-report` and `crates\larp-gpu\src\{queue,queues,list}.rs` (differ from ours: 1948/470/3546 vs 2007/498/3417 lines) | submit earlier and in fewer, larger batches; take upload and mip-copy waits off the graphics queue; remove fences inside one queue (order is guaranteed); port upstream's "skip redundant list clears" (`larp-gpu\src\draw.rs`: field `recycled_clean` in `State` ~line 517, its test ~8483) | gaps in the profile (`-Profile` diag build, log line "the card's time by what ran"); median ms |
| P2 | Barrier and descriptor churn (R5): 4,000-5,600 draws, root-signature and pipeline switches | saved pages `...-barriers.txt`, `...-descriptors.txt`; `DirectX-Specs\d3d\D3D12EnhancedBarriers.md`; `vkd3d-proton\libs\vkd3d\command.c` (descriptor dirty flags near lines 6211, 6245, 7808) | batch barriers into one call, drop read-to-read and redundant transitions, rebind descriptor tables only when dirty | draw/bind counters in the frame line; median ms |
| P3 | Async compute (R2, ~3 ms): `subrender` patches it off | saved page `...-async-compute-and-overlap.txt` (tasks under 0.2 ms do not pay; WFI sources; more than 2 queues serialise without hardware scheduling) | only overlap passes that stress different units (depth pre-pass with RT builds, post-processing); copy work to the copy queue only when not needed soon | median ms on BOTH cards; skip on the 1650 if it loses |
| P4 | Uploads and memory (R3, R7): 1650 over its memory budget (copies of GPU-owned memory ~675 MB, alias pool ~480, upload rings), PCIe x4 | `DirectX-Specs\d3d\D3D12GPUUploadHeaps.md`; upstream `larp-gpu\src\host.rs` line ~4814 (`GPU_UPLOAD` staging); `D3D12MemoryAllocator\docs` and `src` (pools, budgets, defragmentation); `...-memory-and-resources.txt`; `...-async-copy.txt` | try GPU upload heaps for uploads; shrink rings; budget-aware pools; defragment | "own in use" vs budget in the log; refusals count; median ms |
| P5 | 5 programs the translator can not do on the 1650 (`002e93a6cc2aa355 07c93bfb77fecebb 0e64f14fae060d04 96ccb14ef981fd85 dbdbf36298727135`) | `xenia-canary\src\xenia\gpu\dxbc_shader_translator*.cc` and `spirv_shader_translator*.cc` (how a console shader becomes PC code, fetch/ALU handling); `AI Files\Research\Saved web pages\github-com-microsoft-DirectXShaderCompiler-wiki.txt` | dump the 5 (`VICECITY_SHADER_SAVE`), `dxc -dumpbin`, find the construct, compare how xenia handles it, then fix in `vicecity-shader` | `tools\psoharness` builds them on adapter 1; picture on the 1650 |
| P6 | CPU: 7-8 cores busy, ~80 M refused streaming requests a minute (R8) | saved page `...-cpus.txt` (record on workers, submit on its own thread, fewer ExecuteCommandLists); dxvk `src\dxvk\dxvk_context.cpp` for state tracking ideas | back off refused requests with a wake-up instead of polling; submit thread separate from recording | CPU use in the perf panel (F3); median ms |
| P8 | What the title itself does: knobs, native functions, quality/streaming settings we could use or must respect (user-added repo `gta6master-vodka`, a GTA VI Scarlett 1.0.2.1 trainer for the vodka/larp/VIctory runners; MIT) | `GitHub\Repos\3 Game file tools\gta6master-vodka\analysis\` (`native-analysis-scarlett-1.0.2.1.md`, `native-handlers-scarlett-1.0.2.1.tsv`, `pc-config-xrefs.tsv`, `pc-modifier-review.md`, `focus-and-weapon-customization-scarlett.md`), `src\{game_features,focus_lock,host_input}.cpp` (how it hooks the running game), `README.md`; releases page saved in `AI Files\Research\Saved web pages\github-com-dliedke-gta6master-vodka-releases.txt` | READ ONLY for ideas: which title settings or config keys exist (`pc-config-xrefs.tsv`) that could lower GPU cost; how input focus is stolen (F10 menu rework: the trainer avoids vodka's F5-F10 hotkeys, so keep our F10/F3 keys free of clashes). It is a cheat trainer with an injector: never run its binaries or inject it, never copy cheat code into our runtime | a new idea written into this row with the file it came from; any title setting we adopt is tested on both cards |
| P7 | Upstream may already contain fixes (U1/U2, section 8) | `larpcity-upstream` (the mirror `https://github.com/larpcity/larp` was deleted 12-12; it had a NEWER history with `linux\` and Nix files: pull it again with `pull-repo.ps1 -Url https://github.com/larpcity/larp -Group "1 LarpCity (the base)" -Name larpcity-github-mirror` when the Linux work starts), its `docs\` (`architecture.md`, `linux.md`, `frame-generation.md`, `recommended-settings.md`), `tools\{queue-report,caps-probe,frame-report,measure}` | `AI Files\Tools\pull-repo.ps1 -Update larpcity-upstream` daily; list new commits; port by file | same route, same cards |
| P9 | **Upstream commits of 12-13 queued from the patch watch** (our tree differs, none applies mechanically; port by hand, one at a time, each with a test and a 3050+1650 run) | `AI Files\Research\Patches\2026-12-12\larpcity-upstream.patch`; the single-commit patches (names converted) can be rebuilt with `git format-patch -1 <hash>` in `GitHub\Repos\1 LarpCity (the base)\larpcity-upstream` | 04098d2 hash a listed pipeline's key from cached description subtrees (83,515 pipelines are loaded at each start); 8b6daba place NVIDIA preload workers on physical cores by L3 size; 245c7f9 reuse RT update indices, skip unused sizes (R3); 336c190 coalesce repeated checksum/fetch dispatches (R5); c0c3d19 bind zeros for unset root views, cut vertex/index views to their host copy; aef59fa synchronize deferred rectangle copies with piece release; later: c35dbc4 lane pairs, 59e5224 alias pool by need (big cards). DONE: 45ed524 v_permlane in console_lanes (13 Dec, tests pass, not game-tested). Not applicable: 1e8332b | load time of the cache (the loading bar); median ms on both cards vs V1 (3050 41-44, 1650 75-93) |

Rules for this section: add a new row (next free P number) whenever research finds a new angle; write the verdict
(won / lost / blocked, with numbers) in the row. Never delete a row: strike it with `DONE` or `DEAD END` and the number.
A good idea from a reference that is not GPL-compatible is read for the IDEA only; do not copy its code (xenia, vkd3d-proton and
dxvk licenses differ from ours: check the LICENSE in each folder before copying anything verbatim: larpcity-upstream GPL-3.0 (ours too, copying is fine, keep the credit), vkd3d-proton LGPL-2.1, dxvk zlib-style, xenia-canary BSD, D3D12MemoryAllocator MIT, DirectX-Specs CC-BY-4.0).
## 6. In-game screens rework: F10 settings and F3 performance (user spec 12 Dec 2026; BUILT and deployed 12 Dec 2026: only the ~ key opens/closes it (F10, F3, F9 do nothing; Esc stays the game's). Opening or closing it sends the game its own Esc, so the title's pause menu pauses the game behind it (modules/gameinput.rs `press_pause`). Graphics tab = the pictures (upscaler, quality mode, sharpening, frame generation, generator, Reflex, overlay), mouse works; the launcher's upscaler/frame-gen env values are the START values, changes apply live. The Controls tab is built as in the pictures too (Keyboard & mouse: main and second key per action, mouse card; Gamepad: the pad drawn with a card per button; click a key then press the new one, Esc cancels, Delete clears). Ultra quality is not offered in the screen. The loading bar (cached or new pipelines) is one small rounded bar at the bottom left, black at 75 %.)

Design pictures = the spec: `Tests\AI\Recordings_Photos\ingame-ui-design\` (`f10-1-frame-generation.png`, `f10-2-controls-keyboard.png`, `f10-3-controls-gamepad.png`, `f3-1-small.png`, `f3-2-full.png`), drawn over a real game frame by `Runtime\tools\design\ingame-ui-mockups.ps1`. Wait for the user's OK of the pictures before coding.
Now: the in-game menu ("New Look") is text rows: `crates/vicecity-hle/src/settings/look.rs` builds tabs and rows from the option table in `crates/vicecity-hle/src/settings.rs` (pages Graphics, Upscaling, FrameGen, RayTracing, Presets, Advanced, Controls; about 8,000 lines in `settings/`), drawn by `crates/vicecity-gpu/src/overlay.rs` and `overlay/` (a 5x9 pixel font for the menu; `overlay/painted/canvas.rs` already draws with Windows fonts); texts in `locales/*.json`; F3 is `overlay/perf.rs`; input in `modules/gameinput.rs` and `gameinput/mouse.rs`; binds in `controls.ini` (`config/controls-example.ini`). The settings file is `Game\Player Data\<card>\<title id>\settings.ini` (keys documented in its own comments). Upstream rc.4 changed this menu heavily: do the rework on top of upstream's version (section 8) after `tools\rename-upstream-files.ps1`.
Rules (user):
1. F10 is a proper graphical settings screen: real clickable buttons, top tabs, segmented buttons, sliders, a controller picture. NOT text rows, NOT terminal text. Mouse, keyboard and gamepad all navigate it. Theme (user, 12 Dec 2026): the Rockstar Social Club launcher STYLE (style only: no Rockstar logos, fonts or artwork): near-black background, Rockstar yellow (about #FCAF17) text and accents, bubbled round and pill buttons and icon bubbles, clean spacing. The launcher uses the same theme and dark is its DEFAULT. The design pictures in Tests\AI\Recordings_Photos\ingame-ui-design (f10-1-graphics, f10-2-controls-keyboard, f10-3-controls-gamepad, overlay-1-basic, overlay-2-advanced) are now in this theme: get the user's OK before any Rust.
2. Top tabs ONLY two. **Graphics** (was "Frame generation & upscaling"; it also holds the performance overlay toggle, rule 4): upscaler (Off, DLSS, FSR, DittoSR), quality mode, sharpening, frame generation (Off, 2x..6x), generator (DLSS, FSR, MVFG, Layer, Ditto), NVIDIA Reflex; all LIVE; a card says what it means right now (output size, render size) and points to the launcher for everything else. **Controls** with sub tabs: **Keyboard & mouse** (every action with a main and a second key, profile Classic / Modern / Custom, sensitivity, aim sensitivity, invert Y, keyboard driving, Reset / Import / Export of `controls.ini`) and **Gamepad** (a controller picture with a leader line to every button; click a label, then press ANY key, mouse button or pad button; 100% customizable; layouts Default / Southpaw / Custom).
3. Everything else the old menu had (graphics quality, resolution, ray tracing, layer options, diagnostics) is REMOVED from F10 and lives in the launcher: Settings > Advanced settings (BUILT 12 Dec: `launcher\vc-advanced.ps1`, generated from `settings.ini`, tested). Keep the `settings.ini` keys and format unchanged: the game still reads them.
4. The performance overlay has two sizes (user, 12 Dec 2026: it is NOT a separate F3 menu any more but an Off / Basic / Advanced toggle in the F10 Graphics tab; F3 may stay as a quick key: ask at the design review). Small = one rounded line (status dot, fps, ms, 1% low). Full = a clean panel: fps, ms, 1% / 0.1% lows and worst frame, the frame-time graph, bars for card memory, streaming budget, system memory and commit, CPU, pipelines, upscaler, frame generation, and ONE plain-words line about the slowest part. Plain words, no tables. The start size is the launcher toggle (`VICECITY_PERF_OVERLAY` compact / full; F3 cycles small, full, off).
5. Build order: (a) a small widget layer on `overlay/painted/canvas.rs` (rounded rect, button, segmented control, slider, tab, text, hit-testing) with unit tests that RENDER each screen to a PNG on the CPU (no game needed) to compare with the design pictures; (b) F3 small and full; (c) F10 tab 1 on the existing option table (live apply); (d) Controls keyboard (read and write `controls.ini`, key capture); (e) Controls gamepad (the controller drawing, every pad button rebindable, new bind table); (f) delete the old rows and pages; (g) in-game test on both cards with recordings (`tools\run-test.ps1`, F10 opened with `send-input.ps1`). The overlay change may change the build key of the caches: build the candidate `bin\vicecity-x.exe`, warm both cards (night-run), never replace `bin\vicecity.exe` without the user's go. All new texts go into `locales/en.json` first (the build fails on invalid JSON), other languages after the user approves the English.
6. Update README, AGENTS.md and these MDs when each part lands; keep the design pictures in step with the code.

## 7. Folder layout (DONE 12-11; matches `%USERPROFILE%\Documents\AGT 6 EXAMPLE`)

```
Lowend_ViceCity\                          = the git root
  ViceCity.exe  README.txt  README FILES\  the launcher (built, not in git), a short pointer README, and the readmes (players, developers, credits)
  Game\                                   the game files + Caches\<card>\ (per card shader caches) (never in git)   <- config\vicecity.ini points here
  Tests\   AI\{Logs_Notes,Recordings_Photos\<run>}  written by tools\run-test.ps1;   User\...  the user's own tests (do not touch)
  AI Files\                               MARKDOWNS\ (Plan.md LOG.md AGENTS.md)  Skills\  MCP\  Tools\  Research\   - local git history only; ships inside the project repo at the final step (item 14)
  GitHub\                                 LOCAL ONLY (not in the repo): Repos\<group>\<name> only (the pulled reference repos, read only). The tooling, lists and saved pages are in AI Files\Tools\ and AI Files\Research\
                                          (Scripts\ = push-project, pull-repo, index-site, patch-watch + ignore-rules.txt, empty-folders.txt;  Repo lists\ = repos.txt, repo-status.txt, removed.txt, updates.txt;  Patches\ = <date>\ patches + patches.txt;  Research\ = Saved web pages\, websites.txt, Read me first.txt;  Game manifest\)
  Runtime\        the program (git; origin = GitHub Lowend_ViceCity)
      source\                            the Rust workspace (cargo commands run HERE): apps\ crates\ shaders\ locales\ target\ Cargo.toml Cargo.lock rust-toolchain.toml rustfmt.toml .cargo\ .vicecity-root LICENSE
      bin\                                built program + DLLs only (not in git)
      launcher\                           play.ps1 start-game.ps1 check-game.ps1 setup.ps1 vc-config.ps1 vc-record.ps1 (recording) ViceCity.cs
      config\                             vicecity.ini (this PC) game-layout.txt controls-example.ini
      presets\                            Low.ini Medium.ini High.ini
      tools\                              run-test.ps1 send-input.ps1 add-log-entry.ps1 rename-upstream-files.ps1 build-launcher-exe.ps1
                                          upstream\ (audio-tests frame-report measure pr-groups)  psoharness\  work\ (scratch, ignored)
      Data\  logs\  Icons\                       launcher profiles, logs, cover art (not in git); per-card saves + settings.ini are in Game\Player Data\<card>\, the caches in Game\Caches\<card>\
```- `Game\Caches`, `Data`, `bin`, `logs`, `Icons`, `tools\work`, `tools\psoharness\target` are in `AI Files\Tools\ignore-rules.txt`. `tools\work\` holds the upstream clone
  (`upstream\larp`) and backups (`archive\`); debug dumps are deleted after use.
- **Card names:** `launcher\start-game.ps1` names the card from `vicecity adapters`: vendor + model, e.g. "Nvidia 3050",
  "AMD 6700 XT"; it creates `Game\Caches\<card>` and `Game\Player Data\<card>` on first use, so any card works.
- **Policy change in code:** `crates/vicecity-core/src/policy.rs` refuses game-derived output anywhere under the repo
  marker `.vicecity-root` (now in `Runtime\source`) EXCEPT the folders `Caches` and `Data` (`ALLOWED_FOLDERS`, case-insensitive; tests added).
- Launcher root: `AGT6_ROOT`, else `data_root` in `config\vicecity.ini`, else the program folder itself; game: `game_dir` in `config\vicecity.ini`, else
  `Lowend_ViceCity\Game`. Nothing in the launcher or `launcher\setup.ps1` hard-codes a user path.
- **Rename traps already fixed** (check these first if something breaks): a 16-byte file magic could not hold the
  longer name (`dstorage/store.rs` now `b"vicecity dstore\0"`, existing dstorage store files rebuild); a test expected
  the old sort order of env names (`pipeline/manifest.rs`); the shader/pipeline translation caches are keyed by the
  translator sources, so everything recompiled once; settings written under `victory-settings.txt` are not read any
  more (the title's own `settings.ini` is). Renaming rules: LARP->VICECITY, Larp->ViceCity, larp->vicecity,
  VICTORY/VIctory/Victory->ViceCity/VICECITY, victory->vicecity; kept: LarpCity credit and URLs, LICENSE (GPL).

## 8. Upstream watch (new releases may already solve our problems)

Upstream is LarpCity (`larpcity/larp`): official home `https://git.larpcity.xyz/larpcity/larp` (releases
`.../releases`), mirror `https://github.com/larpcity/larp`, site `https://larpcity.xyz/wiki/downloads.html`.
Latest seen 12-11: **v1.3.1-rc.4** (10 Dec, 167 PRs since rc.3: F10 apply-at-once options, 3840x1200 ultrawide,
a CFG-simplify shader pass, skipping redundant command-list clears, GPU_UPLOAD staging, duplicate pipeline compile
removal, `tools/frame-report`, `tools/measure`). A shallow clone of upstream `main` (commit `12419e1`, 12-11) is in
`GitHub\Repos\1 LarpCity (the base)\larpcity-upstream` (docs included; an older clone is still in `tools\work\archive\larpcity-upstream-old-clone`).
Our tree is NOT upstream: 342 of ~500 source files differ in content (it started from a different fork state), and
after the rename every file differs in names. So **always run `tools\rename-upstream-files.ps1` on an upstream copy before
diffing**.
- [ ] **U1 evaluate upstream:** convert a copy of upstream `main` with `rename-upstream-files.ps1`, build it
      (`cargo build --release -p vicecity --features "hwrt subrender"`, needs dxc), run the same `tools\run-test.ps1`
      route on both cards, compare median ms and the contact sheet with ours.
- [ ] **U2 decide:** upstream equal or better -> port OUR patch set onto it and continue there (push to a new branch
      first); ours better -> cherry-pick useful upstream fixes into ours.
- Our patch set (the part to port): `crates/vicecity-gpu/src/{pager,cardmem,texheap,heaps,sparse,shader_replace,
  shader_cache,draw,host,pipeline/host}.rs`, `crates/vicecity-gpu/d3d12ma/shim.cpp`, `crates/vicecity-shader/src/emit/
  {mod,rayquery,shader,host}.rs`, `crates/vicecity-core/src/policy.rs`, `apps/vicecity/{build.rs,src/{run,hooks,main}.rs}`,
  `crates/vicecity-hle/src/settings.rs`, `shaders/replace/no_ray_query.hlsli`, `bin/start-game.ps1`, `launcher\setup.ps1`,
  `README.txt`, `tools/*.ps1`.
- Watch list (refresh daily with `AI Files\Tools\pull-repo.ps1 -Update <name>` and `webfetch` the releases page; log new versions in LOG.md): `larpcity-upstream` (releases `https://git.larpcity.xyz/larpcity/larp/releases`, mirror GitHub), (`larpcity-github-mirror`, deleted 12-12, re-pullable from `https://github.com/larpcity/larp`: newer history with `linux\` and `docs\linux.md`, needed for the Linux migration), `gta6master-vodka` (user-added, `https://github.com/dliedke/gta6master-vodka/releases`; latest seen 2026-12-10.3, commit `3694b6c`; trainer for this title, read for game knowledge only). Add a repo to the watch list when the user names one.
- Daily: `webfetch https://git.larpcity.xyz/larpcity/larp/releases` (fallback the GitHub mirror), `push-project.ps1 -Upstream`;
  log new versions in `LOG.md`. Weekly: `websearch` for other recompilation projects that target Xbox Series titles.

**Patch watch verdicts (12-11), all 8 first patches decided:** larpcity-upstream d8de55f = kept as a fact only (the title committed 35 GB in 2048 MB VirtualAlloc regions in one run: P4, the 4 GB card; no code to port). darner = KEPT, three leads: (a) port `low_commit.rs` idea (warn when Windows commit is nearly out; also a page-file check in the installer wizard, 48-64 GB); (b) the AMD amdxc64 null-pointer fix (`lower/amd.rs`, size query gets its own non-uniform handle) is ALREADY in ours (`vicecity-shader/src/emit/lower.rs` `size_view_handle`); darner only adds an `own_lane.loads` check and a `nonuniform_handles` counter correction: compare when touching that function; (c) `scripts/lowspec-audit.ps1` as the model for an installer hardware report. awesome-gta6-reverse-engineering = KEPT as a map of forks for the vendor goal: larp-amd, larp-frontier (AMD RX6000+/NVIDIA), JustCity (Potato preset, ideas for Low), MacBox GDK (Mac), victory-rx580, GimzzyLarp, LinkoArts-build, sixmoon, victory-bogdy, VIctory-LITE, MiniXS (pull one with pull-repo when its topic comes up). Removed: larpcity-github-mirror, larp-explore (same project as upstream), SixNG (asset tool), AnyPS5 (PS5/Vulkan), GTA6-PC-Port-Archive (issue archive). dxvk = test only. **JustCity (pulled 12-11, group 2):** the Potato detail level is ported as the launcher detail set `Potato` (AGENTS.md section 8, launcher\vc-detail.ps1): the same knobs the title reads from its settings file, which our settings.ini already exposes; JustCity itself patches them into the title's memory (darner-loader detail.rs, offsets from VIctory-Hydra), which we do NOT need. Read in full (12-11): its stage-2 texture streaming (darner-gpu larpmips) is Darner's own re-implementation of what larp already has: our `vicecity-gpu/src/mips.rs` keeps given-back textures on the card, sized against the card's budget (`VICECITY_KEPT_MIPS_MB` override), dropped least recently kept first: NOTHING TO PORT. Its `DARNER_LOD_SCALE` hold has our twin `hooks::lod_scale`. Its `DARNER_WC_NO_BACK` (skip the per-frame write-back of shader writes into write-combined memory; 41 -> 14 ms a frame with ray tracing on an RTX 4050) is Darner's heuristic for what larp solves with `wcheap` (GPU-owned write-combined buffers, in ours too): TO MEASURE with the game (`play.ps1 -Profile`, is `Shadow::gpu_writes` a top item?), no code yet. PORTED: its title-streaming limits (batch ring, job-list caps, pool limit) as opt-in switches (AGENTS.md section 8, `stream_limits.rs`). Not ported: shadow cascade count and shadow distance (no key). F2 bottleneck display unread (we have F3). Of JustCity's 115 default knobs only 5 share a name with ours: most are Darner-specific renames, to be judged one by one when a measurement points at them. Cascade count and shadow distance have no settings.ini key (not ported).

## 9. Reference

```powershell
Set-Location "<ROOT>\Runtime"
cargo test --workspace                       # before deploy (7 groups); run all cargo commands in Runtime\source
cargo build --release -p vicecity --features "hwrt subrender"
Copy-Item target\release\vicecity.exe bin\vicecity.exe -Force          # game closed
Copy-Item target\shader-replace\* bin\shader-replace -Recurse -Force   # includes no-ray-query\
ViceCity.exe                                                   # profile screen (saved S/X + card profiles; launcher\play.ps1 -Profile "Name" or -Mode S -Card 1 = no questions)
powershell -NoProfile -ExecutionPolicy Bypass -File launcher\start-game.ps1 -SeriesS                  # 3050, low level
powershell -NoProfile -ExecutionPolicy Bypass -File launcher\start-game.ps1 -SeriesS -AdapterIndex 1  # 1650, low level
# flags: -Windowed -Ultrawide -NoUpscale -LowAssets -Exe <path> -Profile -Set "NAME=v;NAME2=v"
```
Crates (`crates/vicecity-*`): `core` paths/logging/i18n/policy - `pe` PE reader - `loader` maps the title image -
`hle` Xbox system API, input, settings - `gpu` D3D12.X to host D3D12 (pipelines, memory, upscalers) - `shader`
console shader to DXIL - `formats` textures/audio - `pipeline` offline cache - `game` title patches - `tracy`;
app `apps/vicecity`. Build gotchas: `apps/vicecity/build.rs` compiles `shaders/replace` with dxc (plus the
`no-ray-query` copies); `vicecity-core/build.rs` embeds `locales/*.json`; `.vicecity-root` is the repo marker;
never commit binaries; `Cargo.lock` is ignored. Env vars are `VICECITY_*` (was `LARP_*`).

Machine facts: screen 2560x1080 on the 3050 (HDMI); the 1650 drives no display; 32 GB RAM, 6 cores/12 threads; the 3050's
budget moves 4.2-5.2 GB with other apps (DWM ~1.3 GB); Windows is not in developer mode and we are not admin (no D3D12
debug layer). Master game files on `<backup drive>\` are read-only. Title settings:
`Game\Player Data\<card>\7952987A\settings.ini`.

Crash table: `0x80000003` at `title+0x2279daa` pool full (S1) - `title+0x3e42541` missing `ttdb_graphics.ttpf` -
`0xc0000005` access violation (seen once on the 1650) - `-2005270523` device removed - `-1073740791` out of video
memory - input ignored at start = pipelines still compiling.

## 10. HANDOFF PROMPT (keep as the LAST section; refresh it after every loop pass)

*Written for ANY AI (Claude, opencode, Codex, Gemini, a local model): tool names differ, so read "shell" as your command tool, "read/edit/write" as your file tools. Last refreshed: 12-11 ~22:00. Written so that a model with less reasoning power can follow it step by step. Paste the
block below into a new session. The user may be asleep: never ask them to test.*

```text
/goal Make the Xbox Series title run at 30 fps (median <= 33.3 ms, p95 <= 36 ms) with PS5-launch-era picture quality on BOTH
the RTX 3050 (adapter 0, profile card 1) and the GTX 1650 (adapter 1, card 2), each tested separately, F10 menu reworked.
Do it by repeating this loop without stopping: CODE -> TEST -> DEBUG -> RESEARCH/DOWNLOAD -> UPDATE MDs -> GIT PUSH (only
for a clear improvement) -> repeat. Stop only when Plan.md section 1 holds on both cards.

STEP 0 - MORNING CHECK, then READ. First run AI Files\Tools\patch-watch.ps1 (new upstream patches only; AGENTS.md section 8). Then read, in this order, do not skip:
 1. <ROOT>\AI Files\MARKDOWNS\AGENTS.md  section 0 (where skills, MCPs, chats, GitHub are)
    and section 6 (every tool and how to run it).
 2. Plan.md sections 1, 2, 3, 4, 5, 5a. 3. The newest 10 entries at the END of LOG.md.
 4. Skills: if your tool has a skill tool, load them with it; otherwise just read the files (their content is also in AGENTS.md section 8). They live in <ROOT>\AI Files\Skills
    (vicecity-research explains the repo/website tools). MCPs: AI Files\MCP (none configured yet).

WHERE THINGS ARE
 <ROOT> = the workspace root (= the git repo), the folder that holds AI Files, Game, GitHub, Runtime, Tests and ViceCity.exe.
          On the author's PC it is C:\Program Files (x86)\Personal Projects\Lowend_ViceCity ; on yours it is wherever you cloned it.
          Every path below is relative to <ROOT> (or starts with %USERPROFILE%, the user's home folder).
 Program folder: ...\Runtime   (START EVERY SHELL CALL with Set-Location to it)
 Game files: ...\Game (never touch the read-only master copy on the backup drive)
 Reference repos and website index: ...\GitHub (tools: AI Files\Tools\pull-repo.ps1, AI Files\Tools\index-site.ps1; grep and read the code there)
 Test output: ...\Tests\AI\  (written by tools\run-test.ps1)

THE LOOP, as concrete actions
 CODE     take the first unchecked item of Plan.md section 5 or 5a. Make the smallest change behind an env switch. Use the
          edit/write tools, never paste code into chat. Never `git checkout` to undo your own edit.
 TEST     cargo test -p <crate>; cargo build --release -p vicecity --features "hwrt subrender"; then
          tools\run-test.ps1 -Name <step>   (3050)   and   tools\run-test.ps1 -Name <step> -Gpu 1   (1650). One game at a time, <= 3 minutes.
          Read the printed median ms and the sheet.png. WIN = lower median AND picture not worse. Otherwise undo by hand.
 DEBUG    only if TEST failed: read Tests\AI\Logs_Notes\<step>.log (Plan.md section 4 has the log cheat-sheet), fix, TEST again.
 RESEARCH when: before an item of 5a, after 2 passes without a win, or an unknown crash. grep GitHub and
          AI Files\Tools\index-site.ps1 -Find <word>; then websearch/webfetch; save good pages with index-site.ps1 -Add <url> -Note "why" -Save;
          pull whole projects with AI Files\Tools\pull-repo.ps1 -Url <git url> -Group "<Group>" -Why "...". Run upstream files through tools\rename-upstream-files.ps1
          on a COPY before use. After 3 failed passes on one item: mark it BLOCKED in Plan.md with the numbers and take the next item.
 UPDATE   Plan.md sections 2/5/5a (+ this handoff) for results; tools\add-log-entry.ps1 -Add "what, why, number" for the history (never edit
          LOG.md by hand); AGENTS.md only for new commands/rules; then run tools\check-mds.ps1 (must print 0 failure(s)). Markdown files exist ONLY in AI Files\MARKDOWNS (SKILL.md files in AI Files\Skills).
 PUSH     only when it is a clear improvement (faster, better picture, fixed crash, finished feature): 
          powershell -File AI Files\Tools\push-project.ps1 -Push "what improved, with the number". It runs the tests itself. If it refuses, read why and fix
          the cause; never bypass it. Never push .md, AI Files, GitHub, Game, caches, saves, logs, binaries.

STATE (12-11 ~19:00): project is ViceCity, layout done (Plan.md 7), icons/window name/profile screen/launcher/chat backup all
 working and pushed (GitHub TobyToadLive/Lowend_ViceCity main). Build + 26 test groups pass. The game has NOT been run in
 gameplay since the rename: the user rebuilds the caches themselves and will say when. Numbers before the rename:
 3050 ~46 ms (22 fps), 1650 ~93 ms (11 fps). Biggest untried lever: port upstream's shader optimiser opt.rs (Plan.md 5a row P0).
NEXT: (1) when the user says caches are ready: V1 = run both cards, fix whatever the rename broke. (2) P0 shader optimiser port.
 (3) P1 gaps between GPU lists, P2-P6 in order, then F10 rework (section 6), then the soak run (ask the user first).

HARD RULES
 - Never close herdr-app. Stop only processes named vicecity, vicecity-x, vicecity-diag. One game at a time; tests <= 3 minutes.
 - Do NOT build or warm up caches (-Warmup, preload) unless the user asks. **EXCEPTION, 12 Dec 2026 night: the user authorised the unattended first game session (cache builds on both cards, the candidate build, V1 and the A/B tests: `tools\night-run.ps1`). The rule stands again afterwards.**
 - Never modify the F: master game files; never delete caches or saves without asking.
 - GitHub account is TobyToadLive only (never bb5760057-maker); push only through AI Files\Tools\push-project.ps1.
 - Deploy only tested builds to bin\vicecity.exe (game closed): copy target\release\vicecity.exe and target\shader-replace\*.
 - PowerShell traps: `n not \n in double quotes; $a and $A are the same variable; processes started in a tool call die when it ends
   (use a background shell for long jobs); Rust sources are CRLF (use the edit tool).
 - When unsure which way to go: write the options and your recommendation into LOG.md and choose the one that is cheapest to undo.
 - Report to the user ONLY: a finished milestone, a decision that changes the picture, or something that needs their hands.
```
