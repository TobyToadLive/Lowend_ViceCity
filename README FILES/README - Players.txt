VICECITY - for players
======================

A native Windows runtime for an Xbox Series (Scarlett) title. It runs the title's own x86-64 image in-process, translates
the Xbox system API and the D3D12.X GPU commands onto host D3D12, and works on NVIDIA cards with or without ray tracing
hardware (RTX 3050 and GTX 1650 are the tested cards). It is not a general emulator and it contains NO game files:
you need your own copy of the game.

A joint recompilation runtime: the community's efforts (LarpCity, Vodka, Victory and others) together with the owner's own work. The LarpCity base is GPL-3.0-or-later, so this whole project is too. See "Credits.txt" in this folder and Runtime\source\LICENSE.


WHAT YOU NEED
-------------
 - Windows 10/11 x64 and a graphics card with hardware mesh shaders and a recent driver (NVIDIA GTX 16-series or newer;
   AMD RX 6000 or newer and Intel Arc are expected to work but are NOT tested yet). 32 GB of RAM plus a page file
   (RAM + page file of at least 48 GB: the game asks Windows for 20-35 GB).
 - Your own copy of the game: a folder that contains game_scarlett_master.exe.
 - About 15 GB of free disk space for the caches (compiled shaders, one set per graphics card).
 - Nothing else to install: the installer and the portable zip hold the finished program. The setup fetches Microsoft's
   Agility SDK and the DLSS / FidelityFX files (published and signed by NVIDIA and AMD) for the cards in your PC, and checks
   every download's signature. Only people who build the program themselves from the source need Rust, the Visual Studio
   Build Tools (C++), Git and the Windows 10/11 SDK (it provides dxc.exe); the launcher can install those too (winget).


INSTALLING (four downloads on the repository's Releases page; they all hold the same program)
------------------------------------------------------------------------------
 A. ViceCity-Setup-<version>.exe  the installer: pick a folder (it asks for administrator rights only if the folder needs
                                  them), it unpacks, checks this PC, fetches the vendor files, and opens the launcher.
 B. ViceCity-Portable-<version>.zip  unpack it anywhere you can write and double-click ViceCity.exe. No administrator rights.
 Windows may warn "unknown publisher": the files are not code-signed yet (click "More info", then "Run anyway").
 C. ViceCity-Linux-<version>.tar.gz   Linux package (EXPERIMENTAL, not tested on a real Linux PC yet): unpack it, run "bash install.sh";
                                       it uses Wine or Proton (vkd3d-proton) and tells you what is missing. INSTALL.txt inside.
 D. ViceCity-Mac-<version>.pkg         Mac installer (EXPERIMENTAL, not tested with the game on a real Mac yet, Apple silicon): double-click it. It puts the program in
                                       Applications (ViceCity and ViceCity.app), installs Rosetta if missing, and needs Apple's Game Porting Toolkit or CrossOver to run Windows
                                       programs. It is not signed with an Apple developer ID yet: right-click the file, choose Open, then Open again.
 All four downloads are on the repository's Releases page.


UPDATING
--------
 The launcher's home screen has a "Check for updates" button (it also looks once when it opens). When a newer version is out it turns into "Update now":
 it downloads the new package from the Releases page, checks it against its SHA-256 checksum, closes itself, puts the new files in place and opens again.
 Your profiles, settings, saves, caches and game files are never touched, and there is no need to uninstall or reinstall. Close the game first. If the repository
 is private or you are offline it says so and changes nothing; then install the newer version from the Releases page by hand. (A copy cloned with git updates with git instead.)


FIRST START
-----------
 1. Put your own copy of the game into the "Game" folder (or keep it anywhere and choose the folder in the wizard).
 2. Double-click ViceCity.exe. The first time it walks you through a short setup wizard: this PC, the game folder, graphics,
    your saves (optional), recording, and a last check.
 3. Build the graphics cache once, with no game running (10-60 minutes per graphics card): the wizard offers it
    ("Build graphics cache..."). The first start of the game without it is very slow. The cache belongs to the exact program build and
    its launch settings: after an update, or after you change a launch option, the next start checks it again (a few minutes when the
    graphics driver's stored code still matches, up to an hour when it does not). That is the same for every program of this kind.

TWO RUNTIMES (since 13 Dec 2026)
---------------------------------
 The program has two runtimes. The UNIFIED one (bin\vicecity.exe) is the graphics core of AMER v5.2.4 with ViceCity's own launcher, menu and
 fixes (crowd and traffic sliders, weather fixes from larp-fox). It runs every card with hardware ray tracing (RTX, Arc, Radeon RX 6000 and newer).
 A card WITHOUT hardware ray tracing (GTX 16 and 10 series, RX 5000 and older) runs the runtime from before the merge (bin\legacy\), because the
 unified one removes a GTX 1650's GPU device in most runs. The launcher chooses by itself (Settings > Tools and launch options > Launch
 options > Runtime: auto, unified or legacy). Each runtime keeps its own caches, so a card changes runtime only if you say so.

PLAYING
-------
 Double-click ViceCity.exe. Pick a PROFILE from the drop-down and press the big PLAY button. A profile is a name, Xbox mode
 (Series S: 4-8 GB cards, Series X: 10 GB or more), a graphics card and a quality preset:
     Low      about 4 GB cards (GTX 1650 class): 30 fps, smaller streaming pool
     Medium   6-8 GB cards (RTX 3050 class): 30 fps, the game's full streaming pool
     High     10 GB or more: 60 fps, big pool, upscaler at quality
 The round "i" next to Play tells you how to open the settings screen and the performance screen inside the game
 (~, the key under Esc = settings screen, which pauses the game).
 The Settings page of the launcher holds: Profile Editor (create, edit, delete, import, export profiles), Recording settings,
 the setup wizard again, update check, graphics cache, install and build, and Advanced settings (every option of the game's own
 settings file, explained).
 Before every launch the game folder is checked (launcher\check-game.ps1): misplaced game files are moved into place,
 wrong-size files are replaced from a good copy, unused files are deleted. Your saves and caches are never touched.


RECORDING
---------
 The RECORD button records your play for your own tests. With a second graphics chip (another card or a built-in one) it makes
 a video encoded there; with one card only it takes one screenshot a second plus the game's log, so the game itself is not
 slowed down. Recordings go to Tests\User\Recordings_Photos unless you choose another folder.


WHERE THINGS ARE
----------------
  ViceCity.exe       the launcher (double-click)
  README FILES\      these readmes
  Game\              your game files; Game\Caches\<card> = compiled shaders per card; Game\Player Data\<card> = your saves,
                     settings.ini and the game's logs per card (never deleted by the launcher)
  Tests\             test notes, logs and recordings
  Runtime\           the program: source\ (code), bin\ (built program), launcher\, config\, presets\, tools\, Data\, logs\
 <card> is named from the card, e.g. "Nvidia 3050", "Nvidia 1650", "AMD 6700 XT".


PROBLEMS
--------
 - The game does not start or is very slow the first time: build the graphics cache (see FIRST START step 5).
 - "NOT SUPPORTED" notice: the card has no hardware mesh shaders (GTX 9xx/10xx, RX 400/500, Vega, RX 5000, Intel UHD/Iris Xe).
 - A yellow memory notice: Windows may run out of memory for the game. Close big programs, or use Settings > "Raise page file"
   (needs administrator rights and a restart).
 - Something else: the logs are Runtime\logs\play.log and Runtime\logs\game-repair.log; the game's own log is in Game\Player Data\<card>.
