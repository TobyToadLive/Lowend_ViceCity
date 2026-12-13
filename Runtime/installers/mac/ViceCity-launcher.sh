#!/bin/bash
# ViceCity.app: opens the ViceCity launcher (a Windows program) through Apple's Game Porting Toolkit or CrossOver.
# The prefix (the Windows-style system folder) lives in ~/Library/Application Support/ViceCity; the game goes in /Applications/ViceCity/Game.
APP_DIR="/Applications/ViceCity"
SUPPORT="$HOME/Library/Application Support/ViceCity"
mkdir -p "$SUPPORT"
# (a message box; with VICECITY_NO_DIALOG set, or when no one answers within a minute, the text goes to the terminal instead and nothing waits)
say() {
  if [ -n "${VICECITY_NO_DIALOG:-}" ]; then echo "$1"; return; fi
  /usr/bin/osascript -e "display dialog \"$1\" with title \"ViceCity\" buttons {\"OK\"} default button \"OK\" giving up after 60" >/dev/null 2>&1 || echo "$1"
}
WINE=""
for c in "/usr/local/bin/gameportingtoolkit" "$(command -v wine64 2>/dev/null || true)" "/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/bin/wine"; do
  if [ -n "$c" ] && [ -x "$c" ]; then WINE="$c"; break; fi
done
if [ -z "$WINE" ]; then
  say "ViceCity needs Apple's Game Porting Toolkit or CrossOver to run Windows programs, and neither was found. Install one of them, then open ViceCity again. (More in /Applications/ViceCity/README.txt)"
  exit 1
fi
export WINEPREFIX="$SUPPORT/prefix"
export WINEESYNC=1
cd "$APP_DIR"
exec "$WINE" "$APP_DIR/ViceCity.exe" "$@"