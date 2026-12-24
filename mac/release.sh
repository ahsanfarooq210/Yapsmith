#!/bin/bash
# Releases the version in Info.plist: builds the DMG, checks it installs over the last release, tags the commit,
# pushes only the tag and publishes the DMG with release-notes.md in the public releases repo (this code repo is
# private; installed apps and install.sh update from there).
# GitHub Actions runs it on every merge to main (.github/workflows/release.yml); it ships only when the version is
# new, so a release PR is the Info.plist bump plus release-notes.md. Run it by hand on an up-to-date main if needed.
# Running copies notify within 3 hours (or straight away via Check for Updates… in the menu bar) and install in one click.
set -euo pipefail
cd "$(dirname "$0")"

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
TAG="v$VERSION"
RELEASES=ahsanfarooq210/yapsmith-releases
if curl -fsS -o /dev/null "https://api.github.com/repos/$RELEASES/releases/tags/$TAG" 2>/dev/null; then
  echo "$TAG is already released. To ship a new one, bump the version in a release PR."; exit 0
fi
gh auth status >/dev/null 2>&1 || { echo "Log in to GitHub once first: gh auth login"; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first, so the release matches the code."; exit 1; }
if [ -z "${CI:-}" ]; then # the workflow checks out the merged commit itself
  [ "$(git branch --show-current)" = main ] || { echo "Run this on main, after the release PR is merged."; exit 1; }
  git fetch -q origin main
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "Your main differs from GitHub's. Run git pull first."; exit 1; }
fi

./build.sh dmg

# Installed copies only accept an update signed like themselves: prove the last release would take this one.
LAST=$(curl -fsSL "https://api.github.com/repos/$RELEASES/releases/latest" | grep -o '"browser_download_url": *"[^"]*\.dmg"' | head -1 | cut -d'"' -f4 || true)
if [ -n "$LAST" ]; then
  WORK=$(mktemp -d)
  curl -fsSL -o "$WORK/last.dmg" "$LAST"
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$WORK/mount" "$WORK/last.dmg"
  mkdir "$WORK/installed" && ditto "$WORK/mount/Yapsmith.app" "$WORK/installed/Yapsmith.app"
  hdiutil detach -quiet "$WORK/mount"
  ID() { /usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$1/Contents/Info.plist"; }
  if [ "$(ID "$WORK/installed/Yapsmith.app")" != "$(ID build/Yapsmith.app)" ]; then
    # Installed copies refuse an update with another bundle ID and open the release page instead.
    echo "The bundle ID changed since the last release: installed copies must install this one by hand."
  else
    build/Yapsmith.app/Contents/MacOS/Yapsmith --test-update "build/Yapsmith-$VERSION.dmg" "$WORK/installed/Yapsmith.app" | grep -q "update installed" \
      || { echo "This build isn't signed like the last release, so installed copies would refuse it."; exit 1; }
  fi
  rm -rf "$WORK"
  echo "Installs over ${LAST##*/}"
fi

git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || git tag -a "$TAG" -m "Yapsmith $VERSION"
git push -q origin "$TAG" # only the tag: main changes through pull requests

gh release create "$TAG" "build/Yapsmith-$VERSION.dmg" --repo "$RELEASES" --title "Yapsmith $VERSION" --notes-file release-notes.md
echo "Released $TAG: $(gh release view "$TAG" --repo "$RELEASES" --json url -q .url)"
