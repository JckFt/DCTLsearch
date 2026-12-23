#!/bin/zsh
# Removes everything install.sh put on this Mac, the uninstaller included.
set -eu
APPS="${DCTLS_APPS:-/Applications}"
rm -f "$HOME/Library/Application Support/Blackmagic Design/DaVinci Resolve/Fusion/Scripts/DCTLsearch.scriptlib"
rm -rf "$HOME/Library/Application Support/DCTLsearch"
rm -f "/tmp/dctlsearch-lens-$(id -u).png"
rm -rf "$APPS/DCTLsearch Uninstaller.app"
