#!/usr/bin/env bash
# A nightly test build of the on-device app, published to eepykith/ff7-recomp-iOS-nightly, where
# FlareStore (or SideStore, AltStore) picks it up from
#   https://github.com/eepykith/ff7-recomp-iOS-nightly/releases/latest/download/FF7Recomp-nightly-source.json
# No game in it (package_ondevice_app.sh refuses otherwise). Its build number is this release's
# with the date and time (35.1214.2010): above the release it's built from, below the next one.
#
#   bash tools/publish_nightly.sh ["what to try in it"]
# Needs what package_ondevice_app.sh needs (build-kit-ios, build-ios-toolchain, build-builder).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="eepykith/ff7-recomp-iOS-nightly"
PLIST="$ROOT/ios/FF7Recomp/Resources/Info.plist"
VERSION="$(plutil -extract CFBundleShortVersionString raw "$PLIST")"
BASE="$(plutil -extract CFBundleVersion raw "$PLIST")"
NIGHTLY="$BASE.$(date +%m%d).$(date +%H%M)"
TAG="nightly-$NIGHTLY"
OUT="$ROOT/build-builder/nightly"
mkdir -p "$OUT"
rm -f "$OUT"/FF7Recomp-nightly-*.ipa "$OUT"/FF7Recomp-nightly-source.json

cd "$ROOT"
COMMIT="$(git rev-parse --short HEAD)"
DIRTY=""; git diff --quiet HEAD -- ios src tools || DIRTY=" plus uncommitted changes"
SINCE="$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true)"

# what's in it: the words given, or the commits since the last release
{
  echo "Nightly $NIGHTLY, from $COMMIT$DIRTY. A test build: it can be unfinished."
  if [ -n "${1:-}" ]; then echo; echo "$1"; fi
  if [ -n "$SINCE" ]; then
    echo; echo "Since $SINCE:"
    git log --no-merges -15 --format='- %s' "$SINCE..HEAD"   # -15, not | head: pipefail
  fi
} > "$OUT/notes.txt"

FF7_NIGHTLY="$NIGHTLY" bash "$ROOT/tools/package_ondevice_app.sh" "$VERSION" "$TAG"

IPA="$OUT/FF7Recomp-nightly-$NIGHTLY.ipa"
SOURCE="$OUT/FF7Recomp-nightly-source.json"
echo "== publishing $TAG to $REPO"
gh release create "$TAG" "$IPA" "$SOURCE" --repo "$REPO" --title "Nightly $NIGHTLY" \
  --notes-file "$OUT/notes.txt" --latest >/dev/null

echo "== checking the repo link"
got="$(curl -fsSL "https://github.com/$REPO/releases/latest/download/FF7Recomp-nightly-source.json" \
  | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["apps"][0]["versions"][0]["buildVersion"])')"
[ "$got" = "$NIGHTLY" ] || { echo "the repo link still says $got" >&2; exit 1; }
echo "Nightly $NIGHTLY is up: https://github.com/$REPO/releases/tag/$TAG"
