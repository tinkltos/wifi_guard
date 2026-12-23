#!/bin/sh
set -eu
cd "$(dirname "$0")"
arch=$(uname -m)
app="build/Wi-Fi Guard.app"
mkdir -p "$app/Contents/MacOS" .build
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
if [ "${1:-}" = test ]; then
    swiftc -swift-version 5 -target "$arch-apple-macos13.0" Sources/Checks.swift Sources/Local.swift Tests/main.swift -o .build/tests
    exec .build/tests
fi
cp Info.plist "$app/Contents/"
swiftc -swift-version 5 -target "$arch-apple-macos13.0" -Osize Sources/*.swift -o "$app/Contents/MacOS/WiFiGuard"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$PWD/$app"
