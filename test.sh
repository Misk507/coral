#!/bin/bash
set -eu
cd "$(dirname "$0")"
swiftc -swift-version 5 -module-cache-path "${CORAL_MODULE_CACHE:-$PWD/Modules}" Motion.swift ClaudeHooks.swift Tests.swift -o Tests
./Tests
