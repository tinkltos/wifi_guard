#!/bin/sh
set -eu
cd "$(dirname "$0")"
arch=$(uname -m)
app="${BUILD_DIR:-build}/Wi-Fi Guard.app"
mkdir -p "$app/Contents/MacOS" .build
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
if [ "${1:-}" = test ]; then
    swiftc -swift-version 5 -target "$arch-apple-macos13.0" Sources/Checks.swift Sources/Local.swift Tests/main.swift -o .build/tests
    exec .build/tests
fi
mkdir -p "$app/Contents/Resources"
/usr/bin/swift Scripts/make-icon.swift "$PWD/.build/Guard.iconset"
/usr/bin/iconutil -c icns "$PWD/.build/Guard.iconset" -o "$app/Contents/Resources/Guard.icns"
cp Info.plist "$app/Contents/"
if [ "${1:-}" = universal ]; then
    for target in arm64 x86_64; do
        swiftc -swift-version 5 -target "$target-apple-macos13.0" -Osize Sources/*.swift -o ".build/WiFiGuard-$target"
    done
    /usr/bin/lipo -create .build/WiFiGuard-arm64 .build/WiFiGuard-x86_64 -output "$app/Contents/MacOS/WiFiGuard"
else
    swiftc -swift-version 5 -target "$arch-apple-macos13.0" -Osize Sources/*.swift -o "$app/Contents/MacOS/WiFiGuard"
fi
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$PWD/$app"
