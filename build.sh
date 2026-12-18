#!/bin/bash
set -eu
cd "$(dirname "$0")"
APP="Coral.app/Contents"
mkdir -p "$APP/MacOS" "$APP/Resources"
cp Info.plist "$APP/"
cp Art/*.png "$APP/Resources/"
cp AppIcon.icns "$APP/Resources/"
swiftc -swift-version 5 -O -target arm64-apple-macosx12.0 -module-cache-path "$PWD/Modules" -import-objc-header Strip.h Motion.swift main.swift -o "$APP/MacOS/Coral"
codesign --force --sign - Coral.app
codesign --verify --strict Coral.app
