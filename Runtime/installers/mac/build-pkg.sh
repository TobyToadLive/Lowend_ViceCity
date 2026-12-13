#!/bin/bash
# build-pkg.sh <portable zip> <version> <output folder>   (runs on a Mac: it needs pkgbuild, productbuild, sips, iconutil)
# Builds ViceCity-Mac-<version>.pkg: the portable tree goes to /Applications/ViceCity, a small ViceCity.app (an icon that opens the launcher through
# Apple's Game Porting Toolkit or CrossOver) to /Applications, and postinstall fixes ownership and installs Rosetta. Unsigned unless
# PKG_SIGN_IDENTITY names an installer signing identity ("Developer ID Installer: ...") in the keychain.
set -euo pipefail
ZIP="$1"; VERSION="$2"; OUT="${3:-.}"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d)"; ROOT="$WORK/root"
APPDIR="$ROOT/Applications/ViceCity"; BUNDLE="$ROOT/Applications/ViceCity.app"
mkdir -p "$APPDIR" "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources" "$OUT"
unzip -q "$ZIP" -d "$APPDIR"
cp "$HERE/ViceCity-launcher.sh" "$BUNDLE/Contents/MacOS/ViceCity"; chmod +x "$BUNDLE/Contents/MacOS/ViceCity"
cat > "$BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>ViceCity</string>
<key>CFBundleDisplayName</key><string>ViceCity</string>
<key>CFBundleIdentifier</key><string>com.vicecity.launcher</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleExecutable</key><string>ViceCity</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
# the icon, from the game cover picture that is in the package
COVER="$APPDIR/Runtime/Icons/Game Cover.png"
if [ -f "$COVER" ]; then
  ICONSET="$WORK/AppIcon.iconset"; mkdir -p "$ICONSET"
  for s in 16 32 64 128 256 512; do
    sips -z $s $s "$COVER" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null 2>&1 || true
  done
  cp "$ICONSET/icon_32x32.png" "$ICONSET/icon_16x16@2x.png" 2>/dev/null || true
  cp "$ICONSET/icon_64x64.png" "$ICONSET/icon_32x32@2x.png" 2>/dev/null || true
  cp "$ICONSET/icon_256x256.png" "$ICONSET/icon_128x128@2x.png" 2>/dev/null || true
  cp "$ICONSET/icon_512x512.png" "$ICONSET/icon_256x256@2x.png" 2>/dev/null || true
  iconutil -c icns "$ICONSET" -o "$BUNDLE/Contents/Resources/AppIcon.icns" 2>/dev/null || echo "note: no icon made"
fi
cat > "$APPDIR/README.txt" <<TXT
ViceCity for Mac (EXPERIMENTAL). It runs a Windows program, so it needs Apple's Game Porting Toolkit or CrossOver, and your OWN copy of the game.
1. Copy your game (the folder with game_scarlett_master.exe) into /Applications/ViceCity/Game.
2. Open ViceCity from Applications. The first start builds the graphics cache for your Mac (slow, once).
To remove it: delete /Applications/ViceCity, /Applications/ViceCity.app and ~/Library/Application Support/ViceCity.
TXT
mkdir -p "$WORK/scripts"; cp "$HERE/scripts/"* "$WORK/scripts/"; chmod +x "$WORK/scripts/"*
pkgbuild --root "$ROOT" --identifier com.vicecity.installer --version "$VERSION" --install-location / --scripts "$WORK/scripts" "$WORK/ViceCity-component.pkg"
SIGN=()
if [ -n "${PKG_SIGN_IDENTITY:-}" ]; then SIGN=(--sign "$PKG_SIGN_IDENTITY"); fi
# (macOS ships bash 3.2: an empty array must be expanded like this under set -u)
productbuild --package "$WORK/ViceCity-component.pkg" ${SIGN[@]+"${SIGN[@]}"} "$OUT/ViceCity-Mac-$VERSION.pkg"
rm -rf "$WORK"
echo "built $OUT/ViceCity-Mac-$VERSION.pkg"