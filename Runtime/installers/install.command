#!/usr/bin/env bash
# ViceCity on a Mac: EXPERIMENTAL and UNTESTED. The program is a Windows D3D12 program, so on a Mac it needs Apple's Game Porting
# Toolkit (or CrossOver). Nobody has run this script on a real Mac yet: expect to fix things, and please report them. Apple silicon only.
#   ./install.command [ViceCity-Portable-<version>.zip]     unpacks into ~/ViceCity and makes vicecity.command
set -euo pipefail
cd "$(dirname "$0")"
ZIP="${1:-$(ls -1 ViceCity-Portable-*.zip 2>/dev/null | head -n1 || true)}"
DEST="${VICECITY_DIR:-$HOME/ViceCity}"
say() { printf '%s\n' "$*"; }
missing=0
if [ "$(uname -m)" != "arm64" ]; then say "  WARNING  this is not an Apple silicon Mac; the Game Porting Toolkit needs one"; fi
if /usr/bin/pgrep -q oahd 2>/dev/null; then say "  ok       Rosetta"; else say "  MISSING  Rosetta  ->  softwareupdate --install-rosetta --agree-to-license"; missing=1; fi
WINE=""
for c in "/usr/local/bin/gameportingtoolkit" "$(command -v wine64 2>/dev/null || true)" "/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/bin/wine"; do
  if [ -n "$c" ] && [ -x "$c" ]; then WINE="$c"; break; fi
done
if [ -n "$WINE" ]; then say "  ok       Windows compatibility layer: $WINE"; else say "  MISSING  Game Porting Toolkit or CrossOver  ->  https://developer.apple.com/games/game-porting-toolkit/ or https://www.codeweavers.com"; missing=1; fi
if [ -z "$ZIP" ] || [ ! -f "$ZIP" ]; then say "  MISSING  the portable zip  ->  pass it as the first argument"; missing=1; fi
if [ "$missing" -ne 0 ]; then say "Not ready: fix the lines marked MISSING and run this again."; exit 1; fi
mkdir -p "$DEST"
unzip -o -q "$ZIP" -d "$DEST"
cat > "$DEST/vicecity.command" <<EOF
#!/usr/bin/env bash
cd "$DEST"
export WINEPREFIX="$DEST/prefix"
export WINEESYNC=1
exec "$WINE" "$DEST/ViceCity.exe" "\$@"
EOF
chmod +x "$DEST/vicecity.command"
say "Unpacked into $DEST."
say "Next: copy your own copy of the game into $DEST/Game, then double-click $DEST/vicecity.command."
say "Expect the first start to be slow: the graphics cache is built once for your Mac."