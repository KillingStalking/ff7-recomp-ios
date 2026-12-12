#!/usr/bin/env bash
# The kit FF7Recomp Builder (the Mac app, mac/builder) carries: everything the iOS app needs
# except the game, so the player's Mac only lifts their own ff7_en, compiles it and links it
# into the game's library (mac/builder/build_ipa.py), with LLVM clang and lld and no Apple
# SDK. It holds no game code and no game files, so it can be shared.
#
#   kit/VERSION                 what this kit is
#   kit/LIFT_VERSION            what the lift depends on (a new lifter means a new lift)
#   kit/app/FF7RecompBundled.app  the app, linked here (engine: runtime, FF7 HLE, FFNx,
#                               bgfx/Metal, FFmpeg; the SwiftUI launcher) against a stub of the
#                               game's library, Frameworks/libff7_guest.dylib, which the
#                               player's Mac makes
#   kit/guest/                  for that library: its own state (ff7_guest_globals.c), the engine
#                               functions it calls (imports.txt), what the app needs from it
#                               (exports.txt), and the part of iOS's libSystem it links against
#                               (libSystem.tbd)
#   kit/compile.args            the lifted C's compile flags (@KIT@ @GEN@)
#   kit/include/                the headers the lifted C includes (pcrecomp's recomp32 runtime;
#                               libc/, our minimal C library headers, src/guest/libc)
#   kit/lift/                   the lifter: run_lift.py, gen_extents.py, gen_retn_table.py,
#                               pcrecomp's tools, config/ (the catalog of the 1.02 exe)
#   kit/py/                     the lifter's Python modules (capstone, pefile)
#
#   bash tools/make_builder_kit.sh            # -> build-builder/kit
set -euo pipefail
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
CORE="$ROOT/external/ff7-recomp-core"
B="$ROOT/build-kit-ios"
DD="$ROOT/build-kit-dd"
KIT="$ROOT/build-builder/kit"
# The Python whose capstone and pefile go into the kit: FF7_PYTHON if set, else the first of
# python3 on the PATH and the system's /usr/bin/python3 that has both (Homebrew's python3, when
# first on the PATH, usually has neither).
PY=""
for c in ${FF7_PYTHON:-} python3 /usr/bin/python3; do
  if command -v "$c" >/dev/null && "$c" -c 'import capstone, pefile' 2>/dev/null; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "no Python with capstone and pefile: pip3 install capstone pefile, or set FF7_PYTHON" >&2; exit 1; }
echo "python: $(command -v "$PY") ($("$PY" -c 'import sys; print(sys.version.split()[0])'))"

echo "== the engine for iPhone, without the game"
cmake -S "$ROOT" -B "$B" \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 \
  -DFF7_BUNDLE_GAME=ON -DFF7_PLATFORM=ios -DFF7_BASED_MEMORY=ON \
  -DFF7_NO_GUEST=ON \
  -DCMAKE_C_FLAGS="-ffile-prefix-map=$ROOT=." -DCMAKE_CXX_FLAGS="-ffile-prefix-map=$ROOT=." \
  -DCMAKE_OBJC_FLAGS="-ffile-prefix-map=$ROOT=." -DCMAKE_OBJCXX_FLAGS="-ffile-prefix-map=$ROOT=." \
  >/dev/null   # the kit is shared: no paths of this Mac in it (see the check at the end)
cmake --build "$B" -j "$(sysctl -n hw.ncpu)" --target ff7_guest ff7_core ffnx >/dev/null
FF7_LINK_MODE=bundle FF7_BUILD_DIR="$B" bash "$ROOT/tools/darwin_link_metal_boot.sh" | tail -1
if ar t "$B/libff7_bundle.a" | grep -q '^recomp_'; then
  echo "the kit's engine holds lifted code: refusing" >&2; exit 1
fi
# the game's library defines the register file (FF7_GUEST_DYLIB); two copies would split it
# (and the weak flags of recomp_types.h): checked against what the game library defines
GUEST_STATE='_g_eax _g_mem_base _g_cur_func _g_flag_cf _g_st_i64 _g_cpuid_ecx1 _recomp_yield_hook _g_backedges _ff7_override_bits _ff7_callsite_bits'
for s in $GUEST_STATE; do
  if nm -g -U -j "$B/libff7_bundle.a" 2>/dev/null | grep -qx "$s"; then
    echo "the kit's engine still defines $s (FF7_GUEST_DYLIB missing)" >&2; exit 1
  fi
done

echo "== the app's own code and its link"
python3 "$ROOT/tools/make_user_guide.py" --check     # Settings > User guide matches docs/GUIDE.md
bash "$ROOT/tools/stage_ffnx_runtime.sh"
(cd "$ROOT/ios" && xcodegen generate >/dev/null)
LOG="$DD/build.log"
mkdir -p "$DD"
# The link fails here (no game yet): it is the compile and the link command that are wanted.
xcodebuild -project "$ROOT/ios/FF7Recomp.xcodeproj" -scheme FF7RecompBundled -sdk iphoneos \
  -configuration Release -destination generic/platform=iOS -derivedDataPath "$DD" \
  CODE_SIGNING_ALLOWED=NO FF7_CORE_DIR="$B" build >"$LOG" 2>&1 || true

rm -rf "$KIT"
LINK="$DD/kitlink"     # the app's link as Xcode does it (link.args) and its objects
rm -rf "$LINK"
mkdir -p "$LINK/lib" "$LINK/app/objects" "$KIT/app" "$KIT/guest" "$KIT/include" "$KIT/lift/tools" "$KIT/lift/external/pcrecomp" "$KIT/py"
cp "$B/libff7_bundle.a" "$LINK/lib/libff7_engine.a"
# the game's library (Frameworks/libff7_guest.dylib, linked by build_ipa.py): its own state,
# and the engine functions it calls, which the app exports and the library looks up at load
cp "$ROOT/src/guest/ff7_guest_globals.c" "$KIT/guest/"
cat > "$KIT/guest/imports.txt" <<'IMPORTS'
_ff7_run_callsite
_ff7_run_override
_recomp_lookup
_recomp_lookup_import
_recomp_lookup_manual
_recomp_unimpl
_recomp_unresolved
IMPORTS

"$PY" -I - "$LOG" "$LINK" "$B" "$DD" <<'PY'
import os, shlex, shutil, subprocess, sys
log, kit, b, dd = sys.argv[1:5]
lines = open(log, errors="replace").read().splitlines()
# Xcode prints "Ld <out> normal (in target ...)", then "    cd ...", then the command
cmd = None
for i, line in enumerate(lines):
    if line.startswith("Ld ") and "FF7RecompBundled.app/FF7RecompBundled" in line:
        for nxt in lines[i + 1:i + 6]:
            s = nxt.strip()
            if s.startswith("/") and "clang" in s.split()[0]:
                cmd = shlex.split(s)
                break
        break
if not cmd:
    sys.exit("no link command in the Xcode log: " + log)
sdk = subprocess.run(["xcrun", "--sdk", "iphoneos", "--show-sdk-path"], capture_output=True, text=True).stdout.strip()
toolchain = os.path.dirname(os.path.dirname(os.path.dirname(cmd[0])))     # .../XcodeDefault.xctoolchain
args, skip, objlist = [], 0, None
drop_pairs = {"-add_ast_path", "-dependency_info", "-object_path_lto", "-final_output"}
it = cmd[1:]
i = 0
while i < len(it):
    a = it[i]
    if a == "-Xlinker" and i + 3 < len(it) and it[i + 1] in drop_pairs:
        i += 4 if it[i + 2] == "-Xlinker" else 3
        continue
    if a == "-filelist":
        objlist = it[i + 1]
        args += ["-filelist", "@WORK@/objects.list"]
        i += 2
        continue
    if a == "-o":
        args += ["-o", "@OUT@"]
        i += 2
        continue
    if a.endswith("/libff7_bundle.a"):
        args += ["@GUEST@", "@KIT@/lib/libff7_engine.a"]
        i += 1
        continue
    if (a.startswith("-L") or a.startswith("-F")) and dd in a:
        i += 1
        continue
    args.append(a)
    i += 1
out = []
for a in args:
    a = a.replace(sdk, "@SDK@").replace(toolchain + "/usr/lib/swift/iphoneos", "@SWIFTLIB@").replace(toolchain, "@TOOLCHAIN@")
    if dd in a or b in a:
        sys.exit("link argument still points at this Mac's build: " + a)
    out.append(a)
if "@GUEST@" not in out:
    sys.exit("the link has no libff7_bundle.a")
open(os.path.join(kit, "link.args"), "w").write("\n".join(out) + "\n")
n = 0
for o in open(objlist).read().split():
    shutil.copy2(o, os.path.join(kit, "app", "objects", f"{n:03d}_" + os.path.basename(o)))
    n += 1
print(f"link: {len(out)} arguments, {n} app objects")
PY

APP_BUILT="$DD/Build/Products/Release-iphoneos/FF7RecompBundled.app"
cp -R "$APP_BUILT" "$KIT/app/FF7RecompBundled.app"
rm -rf "$KIT/app/FF7RecompBundled.app/FF7RecompBundled" "$KIT/app/FF7RecompBundled.app/_CodeSignature"

echo "== the app, linked against a stub of the game's library"
cp "$ROOT/src/guest/libSystem.tbd" "$KIT/guest/"
# what the engine reads from the game: the lift's tables (core 1.1: the live dword sites too),
# and the state ff7_guest_globals.c holds
GLOB_O="$DD/ff7_guest_globals.o"
xcrun --sdk iphoneos clang -target arm64-apple-ios17.0 -nostdlibinc -fno-common -c \
  "$ROOT/src/guest/ff7_guest_globals.c" -o "$GLOB_O"
{ printf '%s\n' _recomp_dispatch_table _recomp_dispatch_count _recomp_retn_table _recomp_retn_count \
    _ff7_fn_extents _ff7_fn_extent_count _ff7_code_variants _ff7_code_variant_count \
    _ff7_live_dword_sites _ff7_live_dword_site_count
  nm -g -U -j "$GLOB_O"; } | sort -u > "$KIT/guest/exports.txt"
"$PY" -I - "$KIT/guest/exports.txt" "$DD/libff7_guest.tbd" <<'TBD'
import sys
syms = open(sys.argv[1]).read().split()
open(sys.argv[2], "w").write("--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-ios ]\n"
    "install-name: '@rpath/libff7_guest.dylib'\nexports:\n  - targets: [ arm64-ios ]\n"
    "    symbols: [ " + ", ".join(syms) + " ]\n...\n")
TBD
ls "$LINK"/app/objects/*.o > "$DD/objects.list"
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
TOOLCHAIN="$(dirname "$(dirname "$(dirname "$(xcrun --sdk iphoneos -f clang)")")")"
EXE="$KIT/app/FF7RecompBundled.app/FF7RecompBundled"
ARGS=()
while IFS= read -r a; do
  [[ -z "$a" ]] && continue
  a="${a//@KIT@/$LINK}"; a="${a//@GUEST@/$DD/libff7_guest.tbd}"; a="${a//@OUT@/$EXE}"
  a="${a//@SDK@/$SDK}"; a="${a//@SWIFTLIB@/$TOOLCHAIN/usr/lib/swift/iphoneos}"
  a="${a//@TOOLCHAIN@/$TOOLCHAIN}"; a="${a//@WORK@/$DD}"
  ARGS+=("$a")
done < "$LINK/link.args"
# pull in every engine function the game's library looks up, even those nothing in the app
# calls (left in the archive, the app would die at launch in dyld)
while read -r s; do ARGS+=(-Xlinker -u -Xlinker "$s"); done < "$KIT/guest/imports.txt"
xcrun --sdk iphoneos clang "${ARGS[@]}"
strip -S "$EXE"
otool -L "$EXE" | grep -q '@rpath/libff7_guest.dylib' || { echo "the app does not load the game's library" >&2; exit 1; }

echo "== the lifter and the lifted C's headers and flags"
cp "$CORE"/tools/{run_lift.py,gen_extents.py,gen_retn_table.py} "$KIT/lift/tools/"
cp -R "$CORE/external/pcrecomp/tools" "$KIT/lift/external/pcrecomp/tools"
cp -R "$CORE/config" "$KIT/lift/config"
find "$KIT/lift" -name __pycache__ -prune -exec rm -rf {} +
SITE="$("$PY" -c 'import capstone, os; print(os.path.dirname(os.path.dirname(capstone.__file__)))')"
cp -R "$SITE/capstone" "$SITE/ordlookup" "$SITE/pefile.py" "$KIT/py/"
# Intel Macs too: capstone's library as one file for both (the Intel half from capstone's own
# wheel for that Mac, downloaded once; pip only downloads it, nothing in it runs here)
CAPLIB="$KIT/py/capstone/lib/libcapstone.dylib"
if ! lipo -archs "$CAPLIB" | grep -q x86_64; then
  CAPVER="$("$PY" -c 'import capstone; print(capstone.__version__)')"
  CAPC="$ROOT/build-builder/cache/capstone-x86_64"
  WHL="$CAPC/capstone-$CAPVER-py3-none-macosx_10_9_x86_64.whl"
  if [[ ! -f "$WHL" ]]; then
    mkdir -p "$CAPC"
    "$PY" -m pip download -q --no-deps --only-binary=:all: --platform macosx_10_9_x86_64 \
      --python-version 3.9 "capstone==$CAPVER" -d "$CAPC"
  fi
  rm -rf "$CAPC/whl"
  unzip -q -o "$WHL" 'capstone/lib/libcapstone.dylib' -d "$CAPC/whl"
  lipo -create "$CAPLIB" "$CAPC/whl/capstone/lib/libcapstone.dylib" -output "$CAPLIB.universal"
  mv "$CAPLIB.universal" "$CAPLIB"
fi
lipo -archs "$CAPLIB" | grep -q x86_64 || { echo "capstone has no Intel half" >&2; exit 1; }
find "$KIT/py" -name __pycache__ -prune -exec rm -rf {} +
mkdir -p "$KIT/include/recomp32" "$KIT/include/libc"
cp "$ROOT"/src/guest/libc/*.h "$KIT/include/libc/"
cp "$CORE"/external/pcrecomp/runtime/recomp32/*.h "$KIT/include/recomp32/"
cp "$CORE/src/host/portable_guest.h" "$KIT/include/"
cat > "$KIT/compile.args" <<'ARGS'
-DFF7_BASED_MEMORY
-DRECOMP_STRICT_ICALL
-I@KIT@/include/recomp32
-I@GEN@
-std=gnu11
-target
arm64-apple-ios17.0
-nostdlibinc
-isystem
@KIT@/include/libc
-fPIC
-O1
-w
-fno-strict-aliasing
-ffp-contract=off
-include
@KIT@/include/portable_guest.h
ARGS

echo "== no debug info, no paths of this Mac"
find "$KIT" -name __pycache__ -prune -exec rm -rf {} +
LEAKS="$(grep -rlaF "$HOME" "$KIT" || true)"
if [[ -n "$LEAKS" ]]; then
  echo "the kit still holds paths under $HOME:" >&2; echo "$LEAKS" >&2; exit 1
fi

VERSION="$(cd "$KIT" && find . -type f ! -name VERSION ! -name LIFT_VERSION -print0 | sort -z | xargs -0 shasum | shasum | cut -c1-16)"
echo "$VERSION" > "$KIT/VERSION"
# what the lift depends on (the lifter and its modules): a kit with only new app or engine code
# keeps the player's lift (build_ipa.py)
(cd "$KIT" && find lift py -type f -print0 | sort -z | xargs -0 shasum | shasum | cut -c1-16) > "$KIT/LIFT_VERSION"
echo "kit $VERSION: $(du -sh "$KIT" | cut -f1) in $KIT"
