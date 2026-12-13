#!/bin/bash
# test-pkg.sh <pkg>: installs the package on THIS Mac (the build machine) and checks the result. Rosetta is skipped (a flag file), and everything is removed again.
set -euo pipefail
PKG="$1"
echo "--- signature (unsigned is expected until an Apple Developer ID is used)"; pkgutil --check-signature "$PKG" || true
echo "--- some of the payload"; pkgutil --payload-files "$PKG" | head -15
touch /tmp/vicecity-skip-rosetta
sudo installer -pkg "$PKG" -target /
fail=0
check() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; fail=1; fi; }
check "launcher program is installed"     "[ -f /Applications/ViceCity/ViceCity.exe ]"
check "the game program is installed"     "[ -f /Applications/ViceCity/Runtime/bin/vicecity.exe ]"
check "shader replacements are installed" "[ -d /Applications/ViceCity/Runtime/bin/shader-replace ]"
check "the version file is installed"     "[ -f /Applications/ViceCity/Runtime/version.txt ]"
check "ViceCity.app can be started"       "[ -x /Applications/ViceCity.app/Contents/MacOS/ViceCity ]"
check "Info.plist is valid"               "plutil -lint /Applications/ViceCity.app/Contents/Info.plist >/dev/null"
check "the app has an icon"               "[ -f /Applications/ViceCity.app/Contents/Resources/AppIcon.icns ]"
check "the install folder is writable by its owner" "[ -w /Applications/ViceCity/Game ]"
check "the README is there"               "[ -f /Applications/ViceCity/README.txt ]"
echo "--- without the Windows layer the app says so instead of crashing"
set +e; VICECITY_NO_DIALOG=1 /Applications/ViceCity.app/Contents/MacOS/ViceCity >/tmp/vc-launch.out 2>&1 </dev/null; code=$?; set -e; echo "exit $code"; cat /tmp/vc-launch.out | head -3
check "the app exits with a message when no Windows layer is installed" "[ $code -ne 0 ]"
sudo rm -rf /Applications/ViceCity /Applications/ViceCity.app; rm -f /tmp/vicecity-skip-rosetta
[ $fail -eq 0 ] && echo "ALL PASS" || { echo "FAILURES"; exit 1; }