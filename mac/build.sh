#!/bin/bash
# Builds build/Yapsmith.app (needs Xcode 27, see README.md).
set -euo pipefail
cd "$(dirname "$0")"

swift test
swift build -c release

APP=build/Yapsmith.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/Yapsmith "$APP/Contents/MacOS/Yapsmith"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Sources/Yapsmith/Resources/Fonts "$APP/Contents/Resources/Fonts"
# A stable signing identity keeps the Accessibility permission across rebuilds; ad-hoc signing ("-") loses it every time.
# Create "Yapsmith Dev" once in Keychain Access (see README). shortcut: swap for a Developer ID before shipping to others.
IDENTITY="-"
security find-identity -p codesigning | grep -q '"Yapsmith Dev"' && IDENTITY="Yapsmith Dev"
# An ad-hoc signed release would be refused as an update by every installed copy.
[ "$IDENTITY" = "-" ] && [ -n "${CI:-}" ] && { echo "No Yapsmith Dev certificate in the keychain."; exit 1; }
codesign --force --sign "$IDENTITY" "$APP"
echo "Signed with: $IDENTITY"

echo "Built $APP"

# ./build.sh dmg → build/Yapsmith-<version>.dmg: app on the left, arrow, Applications on the right.
# dmgbuild writes the Finder layout itself, so no Finder automation permission is needed.
if [ "${1:-}" = "dmg" ]; then
  VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
  if [ ! -x .build/dmgenv/bin/dmgbuild ]; then
    python3 -m venv .build/dmgenv
    .build/dmgenv/bin/pip install -q dmgbuild==1.6.5 # last release for the macOS system Python 3.9
  fi
  rm -f "build/Yapsmith-$VERSION.dmg"
  .build/dmgenv/bin/dmgbuild -s Assets/dmg-settings.py -D app="$APP" Yapsmith "build/Yapsmith-$VERSION.dmg"
  echo "Built build/Yapsmith-$VERSION.dmg"
fi
