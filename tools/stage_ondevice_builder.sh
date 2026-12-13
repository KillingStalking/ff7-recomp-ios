#!/usr/bin/env bash
# What the FF7RecompOnDevice app carries to build the game on the device: the Builder kit's
# lifter, headers and game-library files (tools/make_builder_kit.sh), clang's cc1 flags for the
# lifted C, clang's headers, and Python with Capstone and pefile for the lifter
# (tools/build_ios_toolchain.sh). No game code and no game files.
#
#   bash tools/stage_ondevice_builder.sh     # -> build-ios-ondevice
#
#   build-ios-ondevice/ondevice/      the app's "ondevice" folder (a resource folder)
#     VERSION, LIFT_VERSION           the kit's: a new LIFT_VERSION means a new lift on the device
#     cc1.args                        cc1's arguments for one lifted file (@RES@ @KIT@ @GEN@ @SRC@
#                                     @OUT@ @NAME@), one per line
#     cc1-globals.args                the same for kit/guest/ff7_guest_globals.c
#     clang/include                   clang's own headers (@RES@ is ondevice/clang)
#     kit/                            include/, guest/, lift/, py/ (capstone without its Mac library)
#     lift.py                         the lift's driver (src/ios_builder/lift.py)
#     python/lib/                     Python's standard library (BeeWare's layout, .fwork stubs)
#   build-ios-ondevice/Frameworks/    Python, Capstone and Python's native modules as frameworks
#                                     (copied into the app by its "Embed the on-device Builder"
#                                     build phase)
#
# FF7_KIT: the kit (default build-builder/kit); FF7_TOOLCHAIN: the Mac Builder's clang, to
# turn compile.args into cc1 flags (default build-builder/toolchain).
set -euo pipefail
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
KIT="${FF7_KIT:-$ROOT/build-builder/kit}"
MACTC="${FF7_TOOLCHAIN:-$ROOT/build-builder/toolchain}"
TC="$ROOT/build-ios-toolchain"
OUT="$ROOT/build-ios-ondevice"
OD="$OUT/ondevice"
FW="$OUT/Frameworks"
PYX="$TC/python/Python.xcframework"
SLICE="$PYX/ios-arm64"
for need in "$KIT/compile.args" "$MACTC/bin/clang" "$TC/iphoneos/libcapstone.dylib" "$SLICE/Python.framework"; do
  [[ -e "$need" ]] || { echo "missing $need (tools/make_builder_kit.sh, tools/build_toolchain.sh, tools/build_ios_toolchain.sh)" >&2; exit 1; }
done
rm -rf "$OUT"
mkdir -p "$OD/kit" "$OD/clang" "$FW"

echo "== the kit (no game code)"
cp "$KIT/VERSION" "$OD/VERSION"
cp "$KIT/LIFT_VERSION" "$OD/LIFT_VERSION" 2>/dev/null || cp "$KIT/VERSION" "$OD/LIFT_VERSION"
cp -R "$KIT/include" "$KIT/guest" "$KIT/lift" "$OD/kit/"
rsync -a "$KIT/py/" "$OD/kit/py/" --exclude 'capstone/lib' --exclude __pycache__
cp -R "$TC/clang-include" "$OD/clang/include"
cp "$ROOT/src/ios_builder/lift.py" "$OD/lift.py"

echo "== cc1's flags for the lifted C"
python3 -I - "$KIT/compile.args" "$MACTC/bin/clang" "$OD" <<'PY'
import os, shlex, subprocess, sys, tempfile
args_file, clang, od = sys.argv[1:4]
tmp = tempfile.mkdtemp()                    # clang -### wants the source to exist
open(os.path.join(tmp, "ff7src.c"), "w").close()
flags = [f for f in open(args_file).read().split("\n") if f.strip()]
def cc1(flags, src):
    a = [f.replace("@KIT@", "/FF7KIT").replace("@GEN@", "/FF7GEN") for f in flags]
    r = subprocess.run([clang, "-###"] + a + ["-c", src, "-o", "/FF7OUT/x.o"], capture_output=True, text=True,
                       cwd="/")
    line = next((l for l in r.stderr.splitlines() if '"-cc1"' in l), None)
    if line is None:
        sys.exit("clang -### printed no cc1 line:\n" + r.stderr)
    cmd = shlex.split(line)
    cmd = cmd[cmd.index("-cc1") + 1:]
    res = cmd[cmd.index("-resource-dir") + 1]
    out = []
    for c in cmd:
        if c.startswith(("-fdebug-compilation-dir", "-fcoverage-compilation-dir")):
            continue
        if c == "-disable-free":     # cc1 runs inside the app, many times: it must free its memory
            continue
        c = (c.replace(res, "@RES@").replace("/FF7KIT", "@KIT@").replace("/FF7GEN", "@GEN@")
              .replace("/FF7OUT/x.o", "@OUT@").replace(src, "@SRC@").replace("ff7src.c", "@NAME@"))
        if "/Users/" in c or "/Applications/" in c:
            sys.exit("a cc1 argument still points at this Mac: " + c)
        out.append(c)
    return out
main = cc1(flags, os.path.join(tmp, "ff7src.c"))
plain = [f for i, f in enumerate(flags) if f != "-include" and (i == 0 or flags[i - 1] != "-include")]
globs = cc1(plain + ["-fno-common"], os.path.join(tmp, "ff7src.c"))
open(od + "/cc1.args", "w").write("\n".join(main) + "\n")
open(od + "/cc1-globals.args", "w").write("\n".join(globs) + "\n")
print(f"cc1: {len(main)} arguments")
PY

echo "== Python and its native modules, Capstone"
mkplist() {  # name framework-dir
  cp "$PYX/build/iOS-dylib-Info-template.plist" "$2/Info.plist"
  plutil -replace CFBundleExecutable -string "$1" "$2/Info.plist"
  plutil -replace CFBundleIdentifier -string "com.ff7recomp.ondevice.$(echo "$1" | tr '_' '-')" "$2/Info.plist"
}
cp -R "$SLICE/Python.framework" "$FW/"
mkdir -p "$FW/capstone.framework"
cp "$TC/iphoneos/libcapstone.dylib" "$FW/capstone.framework/capstone"
mkplist capstone "$FW/capstone.framework"
mkdir -p "$OD/python/lib"
rsync -a "$PYX/lib/" "$OD/python/lib/" --exclude 'libpython*.dylib' --exclude test --exclude idlelib \
  --exclude tkinter --exclude turtledemo --exclude ensurepip --exclude lib2to3 --exclude __pycache__ \
  --exclude 'site-packages/*'
rsync -a "$SLICE/lib-arm64/" "$OD/python/lib/"
DYN="$OD/python/lib/python3.12/lib-dynload"
for so in "$DYN"/*.so; do
  name=$(basename "$so" | cut -d. -f1)
  fw="$FW/$name.framework"
  mkdir -p "$fw"
  mkplist "$name" "$fw"
  mv "$so" "$fw/$name"
  echo "Frameworks/$name.framework/$name" > "${so%.so}.fwork"
  echo "ondevice/python/lib/python3.12/lib-dynload/$(basename "${so%.so}").fwork" > "$fw/$name.origin"
done
find "$OUT" -name __pycache__ -prune -exec rm -rf {} +
# nothing of the game: no lifted C, no game program (the kit is the one the Mac Builder ships)
if find "$OUT" \( -name 'recomp_*.c' -o -iname 'ff7_en*' -o -iname '*.exe' -o -name 'catalog.json' \) | grep -q .; then
  echo "game code in the app's files: refusing" >&2; exit 1
fi
echo "ondevice: $(du -sh "$OD" | cut -f1), frameworks: $(du -sh "$FW" | cut -f1) ($(ls "$FW" | wc -l | tr -d ' '))"
