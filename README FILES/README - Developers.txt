VICECITY - for developers who work with an AI model
===================================================

This project is built by a loop: you start an AI coding tool in the workspace, paste one prompt, and the AI reads the
project notes, builds, tests, measures and (only for a clear improvement) pushes. You decide; the AI does the work.
The players' readme is "README - Players.txt" in this folder.


1. THE LAYOUT (the whole workspace is one git repository: <ROOT> = the folder with ViceCity.exe)
-----------------------------------------------------------------------------------------------
  ViceCity.exe        the launcher (built by setup)
  README.txt          pointer to README FILES
  README FILES\       the readmes: players, developers (this file), credits
  Game\               the game files (never in git; one text file START HERE.txt is); Game\Caches\<card> shader caches;
                      Game\Player Data\<card> saves and settings
  Tests\              AI\ = the AI's test output, User\ = yours (never in git; one text file is)
  Runtime\            the program folder (only folders at its root):
      source\         the Rust workspace: apps\vicecity, crates\vicecity-*, shaders\, locales\, Cargo.toml, rust-toolchain.toml
                      (run EVERY cargo command here)
      launcher\       everything a player runs (wizard.ps1, play.ps1, start-game.ps1, check-game.ps1, setup.ps1, ...)
      tools\          developer scripts (run-test.ps1, send-input.ps1, check-mds.ps1, add-log-entry.ps1, test-*.ps1)
      bin\ config\ presets\ Data\ logs\ Icons\
  AI Files\           the notes and tooling for the AI: MARKDOWNS\ (Plan.md = goal, loop and work list; AGENTS.md = how to
                      operate and where things are; LOG.md = history), Skills\, MCP\, Tools\ (scripts and tests), Research\ (repo lists, patches,
                      research, game manifest)
  GitHub\Repos\       reference repositories pulled for study (local only, never pushed)


2. WHAT TO INSTALL
------------------
  - Windows 10/11, a GPU with mesh shaders, 32 GB RAM + page file.
  - Git (https://git-scm.com), Rust via rustup (https://rustup.rs), Visual Studio Build Tools with the C++ workload, the Windows
    10/11 SDK (dxc.exe), PowerShell 5.1 or 7. The launcher's installer (Runtime\launcher\install.ps1, or the wizard step
    "Install and build the program") installs the missing ones with winget after asking.
  - ffmpeg for recordings (winget install Gyan.FFmpeg).
  - An AI coding tool (section 4).

  MAKING A RELEASE: Runtime\tools\make-release.ps1 [-Version x] [-Build] [-SkipTests] runs the tests, stages the user tree (the built
  program, no source, nothing personal: it refuses to continue if it finds a profile path or an e-mail address), writes
  ViceCity-Portable-<version>.zip and ViceCity-Setup-<version>.exe (installers\Setup.cs, C#, the zip embedded) and SHA256SUMS.txt into
  GitHub\Releases (stays on this PC; upload the files to the repository's Releases page by hand). Runtime\installers also holds the
  EXPERIMENTAL Linux (install.sh) and Mac (install.command) scripts: untested.
  CODE SIGNING: make-release.ps1 -Sign signs the Windows files with signtool using YOUR certificate, named in the environment variable
  VICECITY_SIGN_ARGS (for example: /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /sha1 <thumbprint>). The plumbing is tested with a
  throw-away self-signed certificate; a certificate Windows trusts has to be bought or issued to the owner (nothing is stored in the repository).


3. SIGNING IN TO GITHUB (once per PC)
-------------------------------------
  The AI never handles a password or token. Sign in yourself, on your own screen:
      git credential-manager github login
  (or push once from Git GUI or GitHub Desktop). The account is TobyToadLive. Then check:
      powershell -File "AI Files\Tools\check-git-login.ps1"
  Exit 0 = signed in. 2 = not signed in (the AI stops and asks you). 3 = a login window is waiting on your screen.
  All project scripts set GIT_TERMINAL_PROMPT=0 and GCM_INTERACTIVE=never. Never run a raw "git push" at GitHub.


4. INSTALLING AN AI TOOL
------------------------
  Either works; the notes are written for any tool with a shell and a file editor. Check the tool's own site for the
  current install command.
    OpenCode     https://opencode.ai        (for example:  npm install -g opencode-ai )
    Claude Code  https://claude.com/claude-code   (for example:  npm install -g @anthropic-ai/claude-code )
  Sign in to the tool as it asks. Start it IN the workspace root (<ROOT>), so it can see every folder.


5. THE START-UP PROMPT AND THE LOOP
-----------------------------------
  Open "AI Files\MARKDOWNS\Plan.md", go to the last section "10. HANDOFF PROMPT", copy the text under it and paste it as the
  first message. It makes the AI: load the skills in AI Files\Skills, run the morning patch watch, read AGENTS.md, Plan.md and
  LOG.md, and carry on with the work list.
  The loop (Plan.md section 3): pick one problem -> read the notes and the reference repos for it -> change the code ->
  build and unit-test -> run one game test (tools\run-test.ps1, at most 3 minutes, recorded) -> compare with the last
  numbers -> update the three notes files (LOG.md through tools\add-log-entry.ps1 -Add) -> only for a clear improvement,
  push. The AI may not ask you to test: it starts, watches and judges the game itself.


6. TESTS (run them after any change; every one must end with "0 failure(s)")
-----------------------------------------------------------------------------
  Rust:          cd Runtime\source ; cargo test --workspace
  Launcher:      powershell -File Runtime\tools\test-launcher.ps1
                 powershell -File Runtime\launcher\wizard.ps1 -SelfTest      (never together with another self-test or test-record)
                 powershell -File Runtime\tools\test-record.ps1 [-NoCapture]
                 powershell -File Runtime\tools\test-advanced.ps1
                 powershell -File Runtime\tools\test-update.ps1
  Git tooling:   "AI Files\Tools\test-repo-tools.ps1", test-patch-watch.ps1, test-vodka-compare.ps1
  Notes:         powershell -File Runtime\tools\check-mds.ps1
  Game:          powershell -File Runtime\tools\run-test.ps1 -Name <step>   (one game at a time; the result says whether memory was clean)


7. PUSH RULES
-------------
  - Push only through   AI Files\Tools\push-project.ps1 -Push "what improved, with the number"
    and only for a clear improvement. "-Check" rehearses every guard and pushes nothing. "-Fresh" replaces the whole history:
    only when the owner asks.
  - Never pushed: game files, Caches, saves, bin, logs, recordings, binaries (except ViceCity.exe), chat logs, AI-tool folders,
    and .md files outside AI Files. The script refuses and unstages if a guard fails; read its message, fix the cause.
  - The test gate: when program code changed, "cargo test --workspace" must pass first.
  - Exactly one README.txt at the root (a pointer) and the readmes in README FILES.
