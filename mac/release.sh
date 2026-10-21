#!/bin/bash
# Publishes the version in Info.plist as a GitHub release with the DMG attached.
# Bump CFBundleShortVersionString and CFBundleVersion in Info.plist, commit, then run ./release.sh
# Installed copies show "Update available" in the menu bar once the release is up.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
TAG="v$VERSION"
gh auth status >/dev/null 2>&1 || { echo "Log in to GitHub once first: gh auth login"; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first, so the release matches the code."; exit 1; }
if gh release view "$TAG" >/dev/null 2>&1; then echo "$TAG is already released. Bump the version in Info.plist."; exit 1; fi

./build.sh dmg
git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || git tag -a "$TAG" -m "Reword $VERSION"
git push -q --follow-tags

gh release create "$TAG" "build/Reword-$VERSION.dmg" --title "Reword $VERSION" --notes-file - <<'EOF'
Hold **fn** to dictate in English, Urdu or Hindi. Select text and press **⌥2** to rewrite it.

**Needs** macOS 26 or later on an Apple silicon Mac (M1 or newer).

**Install**
1. Download the DMG below, open it and drag **Reword** to **Applications**.
2. Open Reword. The first time, macOS blocks it: go to **System Settings › Privacy & Security** and click **Open Anyway**.
3. Allow **Accessibility** and **Microphone**, and add a free AI key in **Settings › AI**.

Full guide: https://github.com/noorxhk/reword#install
EOF
echo "Released $TAG: $(gh release view "$TAG" --json url -q .url)"
