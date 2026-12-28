#!/bin/bash
# Builds PimPid.app and (with --install) copies it to /Applications and launches it.
set -euo pipefail
cd "$(dirname "$0")"
APP=build/PimPid.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
swiftc -O -swift-version 5 Sources/*.swift -o "$APP/Contents/MacOS/PimPid"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x PimPid 2>/dev/null || true
  DEST=/Applications
  rm -rf "$DEST/PimPid.app"
  cp -R "$APP" "$DEST/"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST/PimPid.app"
  /System/Library/CoreServices/pbs -update 2>/dev/null || true
  open "$DEST/PimPid.app"
  echo "Installed to $DEST and launched."
  if [[ -d "$HOME/Applications/PimPid.app" ]]; then echo "Note: an old copy exists at ~/Applications/PimPid.app; you can delete it."; fi
fi
