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
# A stable signing identity keeps the Accessibility permission across rebuilds; ad-hoc signing ("-") loses it every time.
# Create "Reword Dev" once in Keychain Access (see README). shortcut: swap for a Developer ID before shipping to others.
IDENTITY="-"
security find-identity -p codesigning | grep -q '"Reword Dev"' && IDENTITY="Reword Dev"
codesign --force --sign "$IDENTITY" "$APP"
echo "Signed with: $IDENTITY"

echo "Built $APP"

# ./build.sh dmg → build/Reword-<version>.dmg with an Applications shortcut, ready for a GitHub release.
if [ "${1:-}" = "dmg" ]; then
  VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
  STAGE=$(mktemp -d)
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -quiet -volname Reword -srcfolder "$STAGE" -ov -format UDZO "build/Reword-$VERSION.dmg"
  rm -rf "$STAGE"
  echo "Built build/Reword-$VERSION.dmg"
fi
