#!/bin/bash
# Releases the current commit: picks the next version, builds the DMG, checks it installs over the last release, then
# tags the commit and publishes the DMG as a GitHub release in this repo.
# GitHub Actions runs it on every push to main (.github/workflows/release.yml). Run it by hand on an up-to-date main if needed.
# ./release.sh version only prints the version it would release.
set -euo pipefail
cd "$(dirname "$0")"
[ -n "${CI:-}" ] || git fetch -q --tags origin main # releases made on GitHub are tagged there

# One patch above the last tag. For a bigger step (0.6.0, 1.0.0), set CFBundleShortVersionString in Info.plist.
LAST_TAG=$(git tag --list 'v*' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | sort -V | tail -1 || true)
PLIST=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
LAST=${LAST_TAG#v}
VERSION=$PLIST
if [ -n "$LAST" ] && [ "$(printf '%s\n' "$LAST" "$PLIST" | sort -V | tail -1)" = "$LAST" ]; then
  VERSION="${LAST%.*}.$((${LAST##*.} + 1))"
fi
[ "${1:-}" = version ] && { echo "$VERSION"; exit 0; }
export VERSION # build.sh stamps it into the app
TAG="v$VERSION"

if [ -n "$LAST_TAG" ] && [ "$(git rev-parse "$LAST_TAG^{commit}")" = "$(git rev-parse HEAD)" ]; then
  echo "This commit is already released as $LAST_TAG."; exit 0
fi
gh auth status >/dev/null 2>&1 || { echo "Log in to GitHub once first: gh auth login"; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "Commit your changes first, so the release matches the code."; exit 1; }
if [ -z "${CI:-}" ]; then # the workflow checks out the pushed commit itself
  [ "$(git branch --show-current)" = main ] || { echo "Run this on main."; exit 1; }
  [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "Your main differs from GitHub's. Run git pull first."; exit 1; }
fi

./build.sh dmg

# Installed copies only accept an update signed like themselves: prove the last release would take this one.
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
LAST_RELEASE=$(gh release list --limit 50 --json tagName,isLatest -q '.[] | select(.isLatest) | .tagName')
if [ -n "$LAST_RELEASE" ]; then
  gh release download "$LAST_RELEASE" --pattern '*.dmg' --output "$WORK/last.dmg"
  hdiutil attach -quiet -nobrowse -readonly -mountpoint "$WORK/mount" "$WORK/last.dmg"
  mkdir "$WORK/installed" && ditto "$WORK/mount/Yapsmith.app" "$WORK/installed/Yapsmith.app"
  hdiutil detach -quiet "$WORK/mount"
  if [[ "$(codesign -dv "$WORK/installed/Yapsmith.app" 2>&1)" == *Signature=adhoc* ]]; then
    echo "$LAST_RELEASE is ad-hoc signed, so it can't update itself: this one must be installed by hand."
  else
    build/Yapsmith.app/Contents/MacOS/Yapsmith --test-update "build/Yapsmith-$VERSION.dmg" "$WORK/installed/Yapsmith.app" | grep -q "update installed" \
      || { echo "This build isn't signed like $LAST_RELEASE, so installed copies would refuse it."; exit 1; }
    echo "Installs over $LAST_RELEASE"
  fi
fi

{
  echo "## What's new"
  git log --no-merges --format='- %s' ${LAST_TAG:+"$LAST_TAG..HEAD"}
  echo
  cat release-notes.md
} > "$WORK/notes.md"
gh release create "$TAG" "build/Yapsmith-$VERSION.dmg" --target "$(git rev-parse HEAD)" --title "Yapsmith $VERSION" --notes-file "$WORK/notes.md"
