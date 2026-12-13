#!/usr/bin/env bash
# ViceCity on Linux: EXPERIMENTAL and UNTESTED. The program is a Windows D3D12 program, so it runs through Wine or Proton with
# vkd3d-proton (D3D12 on Vulkan). Nobody has run this script on a real Linux PC yet: expect to fix things, and please report them.
#   ./install.sh [ViceCity-Portable-<version>.zip]        unpacks into ~/ViceCity (or $VICECITY_DIR), makes a Wine prefix and vicecity.sh
# Needs: unzip, Wine (9 or newer) or Proton-GE (through umu-run), a Vulkan driver with ray queries and mesh shaders (vulkaninfo),
# and your own copy of the game, put in ~/ViceCity/Game afterwards. It changes nothing outside the folder and ~/.local/share/applications.
set -euo pipefail
cd "$(dirname "$0")"
ZIP="${1:-$(ls -1 ViceCity-Portable-*.zip 2>/dev/null | head -n1 || true)}"
DEST="${VICECITY_DIR:-$HOME/ViceCity}"
say() { printf '%s\n' "$*"; }
missing=0
need() { if command -v "$1" >/dev/null 2>&1; then say "  ok       $1"; else say "  MISSING  $1  ->  $2"; missing=1; fi; }
say "ViceCity (Linux, experimental) - checking this PC"
need unzip "install it with your package manager (apt install unzip / dnf install unzip / pacman -S unzip)"
if command -v umu-run >/dev/null 2>&1; then say "  ok       umu-run (Proton-GE)"; RUNNER="umu"
elif command -v wine >/dev/null 2>&1; then say "  ok       wine ($(wine --version 2>/dev/null))"; RUNNER="wine"
else say "  MISSING  wine or umu-run  ->  install Wine 9+ or umu-launcher with Proton-GE"; missing=1; RUNNER="wine"; fi
if command -v vulkaninfo >/dev/null 2>&1; then
  if vulkaninfo 2>/dev/null | grep -qi 'VK_KHR_ray_query'; then say "  ok       Vulkan ray queries"; else say "  WARNING  no VK_KHR_ray_query: ray-traced shadows will not work on this driver"; fi
  if vulkaninfo 2>/dev/null | grep -qi 'VK_EXT_mesh_shader'; then say "  ok       Vulkan mesh shaders"; else say "  WARNING  no VK_EXT_mesh_shader: the program may refuse this card"; fi
else say "  MISSING  vulkaninfo  ->  install vulkan-tools (apt) / vulkan-tools (dnf) / vulkan-tools (pacman)"; missing=1; fi
if [ -z "$ZIP" ] || [ ! -f "$ZIP" ]; then say "  MISSING  the portable zip  ->  pass it as the first argument"; missing=1; fi
if [ "$missing" -ne 0 ]; then say "Not ready: fix the lines marked MISSING and run this again."; exit 1; fi
case "$DEST" in *[!\ -~]*) say "WARNING: the folder name has non-ASCII characters; Wine may not find it. Use VICECITY_DIR=/path/with/ascii";; esac
mkdir -p "$DEST"
unzip -o -q "$ZIP" -d "$DEST"
export WINEPREFIX="$DEST/prefix"
if [ "$RUNNER" = "wine" ]; then wineboot -u >/dev/null 2>&1 || true; fi
cat > "$DEST/vicecity.sh" <<EOF
#!/usr/bin/env bash
# Starts the ViceCity launcher through ${RUNNER}.
cd "$DEST"
export WINEPREFIX="$DEST/prefix"
export VKD3D_CONFIG="\${VKD3D_CONFIG:-dxr}"
export WINEDLLOVERRIDES="\${WINEDLLOVERRIDES:-}"
if [ "$RUNNER" = "umu" ]; then exec umu-run "$DEST/ViceCity.exe" "\$@"; else exec wine "$DEST/ViceCity.exe" "\$@"; fi
EOF
chmod +x "$DEST/vicecity.sh"
mkdir -p "$HOME/.local/share/applications"
cat > "$HOME/.local/share/applications/vicecity.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=ViceCity
Exec=$DEST/vicecity.sh
Terminal=false
Categories=Game;
EOF
say ""
say "Unpacked into $DEST."
say "Next: copy your own copy of the game into $DEST/Game, then run $DEST/vicecity.sh (the wizard opens)."
say "The first start builds the graphics cache for your card; it can take a long time under a compatibility layer."