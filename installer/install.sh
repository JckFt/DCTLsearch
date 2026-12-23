#!/bin/zsh
# Installs DCTLsearch for this user: the library, the script Resolve runs at start, the uninstaller.
set -eu
SRC="${0:A:h}"
DEST="$HOME/Library/Application Support/DCTLsearch"
SCRIPTS="$HOME/Library/Application Support/Blackmagic Design/DaVinci Resolve/Fusion/Scripts"
APPS="${DCTLS_APPS:-/Applications}"
LIB=("$SRC"/DCTLsearch-*.dylib); LIB="${LIB[1]:t}"
mkdir -p "$DEST" "$SCRIPTS"
# Older builds are removed first: a loaded one stays valid in memory until Resolve quits.
rm -f "$DEST"/DCTLsearch-*.dylib(N)
cp "$SRC/$LIB" "$DEST/$LIB"
sed "s/@LIBRARY@/$LIB/" "$SRC/DCTLsearch.scriptlib" > "$SCRIPTS/DCTLsearch.scriptlib"
rm -rf "$APPS/DCTLsearch Uninstaller.app"
ditto "$SRC/DCTLsearch Uninstaller.app" "$APPS/DCTLsearch Uninstaller.app"
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true
