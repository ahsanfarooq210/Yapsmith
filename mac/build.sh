#!/bin/bash
# Builds build/Reword.app with only the Command Line Tools (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
.build/release/Reword --self-test

APP=build/Reword.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/Reword "$APP/Contents/MacOS/Reword"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# A stable signing identity keeps the Accessibility permission across rebuilds; ad-hoc signing ("-") loses it every time.
# Create "Reword Dev" once in Keychain Access (see README). shortcut: swap for a Developer ID before shipping to others.
IDENTITY="-"
security find-identity -p codesigning | grep -q '"Reword Dev"' && IDENTITY="Reword Dev"
# An ad-hoc signed release would be refused as an update by every installed copy.
[ "$IDENTITY" = "-" ] && [ -n "${CI:-}" ] && { echo "No Reword Dev certificate in the keychain."; exit 1; }
codesign --force --sign "$IDENTITY" "$APP"
echo "Signed with: $IDENTITY"

echo "Built $APP"

# ./build.sh dmg → build/Reword-<version>.dmg: app on the left, arrow, Applications on the right.
# dmgbuild writes the Finder layout itself, so no Finder automation permission is needed.
if [ "${1:-}" = "dmg" ]; then
  VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
  if [ ! -x .build/dmgenv/bin/dmgbuild ]; then
    python3 -m venv .build/dmgenv
    .build/dmgenv/bin/pip install -q dmgbuild==1.6.5 # last release for the macOS system Python 3.9
  fi
  rm -f "build/Reword-$VERSION.dmg"
  .build/dmgenv/bin/dmgbuild -s Assets/dmg-settings.py -D app="$APP" Reword "build/Reword-$VERSION.dmg"
  echo "Built build/Reword-$VERSION.dmg"
fi
