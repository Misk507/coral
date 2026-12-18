#!/bin/bash
# No package managers, network requests, or edits to Claude settings.
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in
    ""|--no-hooks) ;;
    --remove-hooks) echo "Open Coral from its menu bar icon and uncheck Claude Code alerts."; exit 0 ;;
    *) echo "Usage: ./install.sh [--no-hooks]"; exit 2 ;;
esac
if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Install Apple's Command Line Tools with xcode-select --install."
    exit 1
fi
bash build.sh
bash test.sh
dir="$HOME/Applications"
mkdir -p "$dir"
if pgrep -x -u "$(id -u)" Coral >/dev/null; then
    echo "Choose Quit Coral from the pet menu and run this script again."
    exit 1
fi
stage="$(mktemp -d "$dir/.coral-install.XXXXXXXX")"
trap 'rmdir "$stage" 2>/dev/null || true' EXIT
ditto Coral.app "$stage/Coral.app"
codesign --verify --strict "$stage/Coral.app"
if [[ -e $dir/Coral.app ]]; then
    id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$dir/Coral.app/Contents/Info.plist")
    [[ "$id" == local.Coral.ControlStrip ]] || { echo "A different app already uses this name."; exit 1; }
    mv "$dir/Coral.app" "$stage/previous.app"
fi
if ! mv "$stage/Coral.app" "$dir/Coral.app"; then
    if [[ -e "$stage/previous.app" ]]; then mv "$stage/previous.app" "$dir/Coral.app"; fi
    exit 1
fi
if [[ -d "$stage/previous.app" ]]; then
    mv "$stage/previous.app" "$HOME/.Trash/Coral-$(basename "$stage").app" || echo "Previous copy saved in $stage."
fi
open "$dir/Coral.app"
echo "Click the pet in the menu bar, open Coral on the Touch Bar, and enable Claude Code alerts if desired."
