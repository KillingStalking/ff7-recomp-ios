#!/usr/bin/env bash
# The release's FF7Recomp app: FF7RecompOnDevice (it builds the game on the device from the
# player's own files; no game code in it), and FF7Recomp's repo for app stores (AltStore's
# source format, read by SideStore, FlareStore and others), which lists it. Both go on the release next to the Builder zips:
#   build-builder/release/FF7Recomp-X.ipa
#   build-builder/release/FF7Recomp-source.json
# The app finds the source at releases/latest/download/FF7Recomp-source.json, and the IPA in the
# release's assets (BuilderUpdate.swift).
#
#   bash tools/package_ondevice_app.sh X [TAG]     # TAG defaults to vX
# Needs, from the steps before: tools/make_builder_kit.sh (build-kit-ios, build-builder/kit),
# tools/build_ios_toolchain.sh (build-ios-toolchain), tools/package_builder.sh (build-builder/toolchain).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:?version, e.g. 0.13}"
TAG="${2:-v$VERSION}"
REPO="eepykith/ff7-recomp-ios"
OUT="$ROOT/build-builder/release"
DD="$ROOT/build-ios-ondevice/dd"
mkdir -p "$OUT"

for need in "$ROOT/build-kit-ios/libff7_bundle.a" "$ROOT/build-ios-toolchain/iphoneos/libff7_toolchain.a"; do
  [ -f "$need" ] || { echo "missing $need (see the header)" >&2; exit 1; }
done

echo "== what the app carries"
bash "$ROOT/tools/stage_ondevice_builder.sh" | tail -1

echo "== FF7RecompOnDevice"
(cd "$ROOT/ios" && xcodegen generate >/dev/null)
xcodebuild -project "$ROOT/ios/FF7Recomp.xcodeproj" -scheme FF7RecompOnDevice -configuration Release \
  -sdk iphoneos -derivedDataPath "$DD" CODE_SIGNING_ALLOWED=NO build 2>&1 | grep -E "error:|BUILD (SUCC|FAIL)" | sort -u
APP="$DD/Build/Products/Release-iphoneos/FF7RecompOnDevice.app"
[ -d "$APP" ] || { echo "no app built" >&2; exit 1; }
have="$(plutil -extract CFBundleShortVersionString raw "$APP/Info.plist")"
[ "$have" = "$VERSION" ] || [ "${VERSION%%[a-z]*}" = "$have" ] || {
  echo "the app says $have, not $VERSION: bump Info.plist and project.yml first" >&2; exit 1; }

echo "== no game in it"
if find "$APP" \( -name 'recomp_*.c' -o -iname 'ff7_en*' -o -iname '*.exe' -o -name 'catalog.json' -o -iname '*.lgp' \) | grep -q .; then
  echo "game files in the app: refusing" >&2; exit 1
fi
if nm -gU "$APP/Frameworks/FF7RecompKit.dylib" | grep -qE " _(recomp_dispatch_table|sub_[0-9A-Fa-f]{8})$"; then
  echo "lifted code in FF7RecompKit: refusing" >&2; exit 1
fi
if nm -gU "$APP/Frameworks/libff7_guest.dylib" | grep -q " _recomp_dispatch_table" \
   && [ "$(nm -gU "$APP/Frameworks/libff7_guest.dylib" | wc -l)" -gt 200 ]; then
  echo "the stand-in game library holds more than the stand-in: refusing" >&2; exit 1
fi

echo "== FF7Recomp-$VERSION.ipa"
IPA="$OUT/FF7Recomp-$VERSION.ipa"
STAGE="$(mktemp -d)"
mkdir -p "$STAGE/Payload"
cp -R "$APP" "$STAGE/Payload/"
rm -f "$IPA"
(cd "$STAGE" && zip -qry "$IPA" Payload)
rm -rf "$STAGE"

echo "== FF7Recomp-source.json"
NOTES="$ROOT/docs/releases/$TAG.md"
python3 -I - "$APP/Info.plist" "$IPA" "$VERSION" "$TAG" "$REPO" "$NOTES" "$OUT/FF7Recomp-source.json" <<'PY'
import datetime, json, os, plistlib, re, sys
plist_path, ipa, version, tag, repo, notes, out = sys.argv[1:8]
info = plistlib.load(open(plist_path, "rb"))
raw = f"https://raw.githubusercontent.com/{repo}/main"
about = "Final Fantasy VII, recompiled for iPhone and iPad. You need your own Steam copy: FF7Recomp downloads it from Steam and builds the game on your device (about 6 minutes), signed with the certificate your app store signs FF7Recomp with."
what = f"FF7Recomp {version}."
if os.path.exists(notes):
    # the release notes' first paragraph
    paras = [p.strip() for p in open(notes).read().split("\n\n") if p.strip() and not p.lstrip().startswith("#")]
    if paras:
        what = re.sub(r"\s+", " ", paras[0])
        what = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", what)    # SideStore shows plain text: no
        what = re.sub(r"(\*\*|__|\*|`)", "", what)                  # links, bold or code marks
source = {
    "name": "FF7Recomp",
    "identifier": "com.ff7recomp.source",
    "subtitle": "Final Fantasy VII, recompiled for iOS",
    "description": about,
    "iconURL": f"{raw}/ios/FF7Recomp/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png",
    "website": f"https://github.com/{repo}",
    "sourceURL": f"https://github.com/{repo}/releases/latest/download/FF7Recomp-source.json",
    "tintColor": "#2E9E73",
    "apps": [{
        "name": "FF7Recomp",
        "bundleIdentifier": info["CFBundleIdentifier"].replace("$(PRODUCT_BUNDLE_IDENTIFIER)", "com.ff7recomp.ios"),
        "developerName": "eepykith",
        "subtitle": "Final Fantasy VII for iPhone and iPad",
        "localizedDescription": about + " Not affiliated with Square Enix.",
        "iconURL": f"{raw}/ios/FF7Recomp/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png",
        "tintColor": "#2E9E73",
        "category": "games",
        "versions": [{
            "version": info["CFBundleShortVersionString"],
            "buildVersion": str(info["CFBundleVersion"]),
            "marketingVersion": version,
            "date": datetime.date.today().isoformat(),
            "localizedDescription": what,
            "downloadURL": f"https://github.com/{repo}/releases/download/{tag}/FF7Recomp-{version}.ipa",
            "size": os.path.getsize(ipa),
            "minOSVersion": info.get("MinimumOSVersion", "17.0"),
        }],
        # what SideStore checks against the IPA: no entitlements (unsigned), its privacy texts
        "appPermissions": {
            "entitlements": [],
            "privacy": {k: v for k, v in info.items() if k.startswith("NS") and k.endswith("UsageDescription")},
        },
    }],
    "news": [],
}
if source["apps"][0]["bundleIdentifier"] != "com.ff7recomp.ios":
    sys.exit("the app's ID is " + source["apps"][0]["bundleIdentifier"] + ", not com.ff7recomp.ios")
json.dump(source, open(out, "w"), indent=2)
print(f"{out}: {version} (build {info['CFBundleVersion']}), {os.path.getsize(ipa) / 1048576:.0f} MB")
PY
shasum -a 256 "$IPA" "$OUT/FF7Recomp-source.json"
