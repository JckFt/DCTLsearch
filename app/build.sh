#!/bin/zsh
# Builds into build/ and tries the library outside Resolve. The name carries a hash: a loaded library is never overwritten.
set -eu
cd "${0:A:h}"; mkdir -p build
QT="/Applications/DaVinci Resolve/DaVinci Resolve.app/Contents/Frameworks"
LIBS=("$QT/libQt5Core.5.dylib" "$QT/libQt5Gui.5.dylib" "$QT/libQt5Widgets.5.dylib")
I="$PWD/../third_party/qt/out/include"   # Qt 5.15.2 headers, made by ../third_party/qt-headers.sh
[[ -d "$I/QtCore" ]] || { echo "Qt headers missing: run: zsh third_party/qt-headers.sh" >&2; exit 1; }
FLAGS=(-std=c++17 -fobjc-arc -O1 -arch arm64 -mmacosx-version-min=13.0 -Wall -Wno-deprecated-declarations -DQT_NO_KEYWORDS -DQT_NO_DEBUG
       -isystem "$I" -isystem "$I/QtCore" -isystem "$I/QtGui" -isystem "$I/QtWidgets")
ID="$(cat dctlsearch.mm | shasum -a 256 | cut -c1-8)"
clang++ $FLAGS -DBUILD=$ID -dynamiclib -fvisibility=hidden dctlsearch.mm -o "build/DCTLsearch-$ID.dylib" $LIBS -framework AppKit
clang++ $FLAGS selftest.mm -o build/selftest $LIBS -framework Cocoa -Wl,-rpath,"$QT"
T="$(mktemp -d /tmp/dctls.XXXX)"; trap 'rm -rf "$T"' EXIT
QT_QPA_PLATFORM_PLUGIN_PATH="$QT/../PlugIns/platforms" build/selftest "build/DCTLsearch-$ID.dylib" "$T"
echo "$ID" > build/latest; echo "built build/DCTLsearch-$ID.dylib"
