#!/bin/bash
# Keep installation inside a function so an incomplete download cannot run a partial installer.
install_coral() (
    set -euo pipefail
    fail() { printf 'Coral: %s\n' "$1" >&2; exit 1; }

    [[ "$(uname -s)" == Darwin ]] || fail 'A MacBook Pro with a Touch Bar is required.'
    [[ "$(id -u)" != 0 ]] || fail 'Run this as your normal user without sudo.'
    major="$(sw_vers -productVersion)"
    minimum=13
    if [[ "$(uname -m)" == arm64 || "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" == 1 ]]; then
        minimum=12
    fi
    [[ "${major%%.*}" -ge "$minimum" ]] || fail "This build needs macOS $minimum or later."

    dir="$HOME/Applications"
    target="$dir/Coral.app"
    bundle=local.Coral.ControlStrip
    zip=Coral-1.2.2.zip
    digest=22d71c14ef9c396e05bd56e2cc5fa35bb501f5c6f405fd250346af32f5cb9820
    matches_coral() {
        [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist")" == "$bundle" ]]
    }

    if [[ -e "$target" || -L "$target" ]]; then
        matches_coral "$target" || fail "A different app already exists at $target."
        printf 'Opening your existing Coral app.\n'
        open "$target"
        exit 0
    fi

    mkdir -p "$dir"
    stage="$(mktemp -d "$dir/.coral.XXXXXXXX")"
    trap 'rm -rf -- "$stage"' EXIT
    printf 'Downloading Coral…\n'
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 --max-time 90 \
        "https://raw.githubusercontent.com/Misk507/coral/main/download/$zip" -o "$stage/$zip" \
        || fail 'Download failed. Check your connection and try again.'
    actual="$(shasum -a 256 < "$stage/$zip")"
    [[ "${actual%% *}" == "$digest" ]] || fail 'Checksum mismatch. Nothing was installed.'
    ditto -x -k "$stage/$zip" "$stage"
    matches_coral "$stage/Coral.app" || fail 'Unexpected app in archive.'
    codesign --verify --strict --all-architectures "$stage/Coral.app"
    [[ ! -e "$target" && ! -L "$target" ]] || fail 'Coral was installed by another process.'
    mv "$stage/Coral.app" "$target"
    open "$target" || fail 'Could not open Coral. See the source build in GUIDE.md.'
    printf 'Coral is in your menu bar.\n'
)
install_coral
