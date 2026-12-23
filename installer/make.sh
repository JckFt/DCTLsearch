#!/bin/zsh
# Builds the library and dist/"Install DCTLsearch.app".
set -eu
cd "${0:A:h}"; zsh ../app/build.sh
ID="$(cat ../app/build/latest)"; OUT="../dist"; rm -rf "$OUT"; mkdir -p "$OUT"
APP="$OUT/Install DCTLsearch.app"; RES="$APP/Contents/Resources"
osacompile -o "$APP" install.applescript
UN="$RES/DCTLsearch Uninstaller.app"
osacompile -o "$UN" uninstall.applescript
cp uninstall.sh "$UN/Contents/Resources/"; chmod +x "$UN/Contents/Resources/uninstall.sh"
cp install.sh DCTLsearch.scriptlib "../app/build/DCTLsearch-$ID.dylib" "$RES/"; chmod +x "$RES/install.sh"
# The lens on Resolve's grey, for both. Script apps also carry an icon catalogue that would win over the .icns.
T="$(mktemp -d)"; swift icon.swift "$T/lens.iconset"; iconutil -c icns "$T/lens.iconset" -o "$T/lens.icns"
for a in "$APP" "$UN"; do
    cp "$T/lens.icns" "$a/Contents/Resources/applet.icns"; rm -f "$a/Contents/Resources/Assets.car"
    plutil -remove CFBundleIconName "$a/Contents/Info.plist" 2>/dev/null || true
done
cp "$T/lens.iconset/icon_512x512.png" ../app/build/icon.png; rm -rf "$T"
# Signed for this Mac only (no Developer ID): the inner app first.
codesign --force -s - "$UN"; codesign --force -s - "$APP"
echo "built ${APP:A}"
