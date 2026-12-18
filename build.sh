#!/bin/bash
set -eu
umask 022
cd "$(dirname "$0")"
APP="Coral.app/Contents"
mkdir -p "$APP/MacOS" "$APP/Resources"
cp Info.plist "$APP/"
cp Art/*.png "$APP/Resources/"
cp AppIcon.icns "$APP/Resources/"
swiftc -swift-version 5 -O -target $(uname -m)-apple-macosx12.0 -module-cache-path "${CORAL_MODULE_CACHE:-$PWD/Modules}" -import-objc-header Strip.h Motion.swift ClaudeHooks.swift main.swift -o "$APP/MacOS/Coral"
codesign --force --sign - Coral.app
codesign --verify --strict Coral.app
