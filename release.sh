#!/bin/bash
# Builds a universal (Apple Silicon + Intel) PimPid.app and zips it into release/.
set -euo pipefail
cd "$(dirname "$0")"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
APP=release/PimPid.app
rm -rf release && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $arch-apple-macos13.0 Sources/*.swift -o build/PimPid-$arch
done
lipo -create build/PimPid-arm64 build/PimPid-x86_64 -output "$APP/Contents/MacOS/PimPid"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
ditto -c -k --keepParent "$APP" "release/PimPid-$VERSION-beta.zip"
rm -rf "$APP"
shasum -a 256 "release/PimPid-$VERSION-beta.zip" | tee "release/PimPid-$VERSION-beta.zip.sha256"
