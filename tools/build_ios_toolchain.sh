#!/usr/bin/env bash
# What the app needs to build the game on the device itself (no Mac, no JIT): clang and lld
# from LLVM's own source release, built for iOS (arm64, AArch64 only) as one static library
# with two C entry points (src/ios_builder/ff7_toolchain.h); Capstone for the lifter; Python
# for iOS (BeeWare's Python-Apple-support) to run the lifter. Each download is pinned by
# its SHA-256.
#
#   bash tools/build_ios_toolchain.sh      # -> build-ios-toolchain (about 40 minutes, once)
#
#   build-ios-toolchain/iphoneos/libff7_toolchain.a   cc1 + lld + LLVM, and ff7_toolchain.cpp
#   build-ios-toolchain/iphoneos/libcapstone.dylib    Capstone 5 (x86 only)
#   build-ios-toolchain/clang-include                 clang's own headers (stdint.h, ...)
#   build-ios-toolchain/python                        Python.xcframework and its standard library
#   build-ios-toolchain/LICENSES                      LLVM, Capstone and Python's licences
#
# The LLVM source is the one tools/build_toolchain.sh uses (build-toolchain/dl), fetched if
# missing. Device only: the simulator build of the app has no on-device Builder.
set -euo pipefail
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
LLVM_VER=23.1.6
LLVM_SHA256=d3b86ab29cfb4445a6652e5c2642ccc75e04e38084dde3701d323320f35a31da
CS_VER=5.0.7
CS_SHA256=871f18b78e2c77e39aa0a448e135b856c0c71a0398bb1bc779ef59458f83e275
PY_TAG=3.12-b14
PY_FILE=Python-3.12-iOS-support.b14.tar.gz
PY_SHA256=60eea051ebccdca4fd87121ac61e901fcb1fdfca4220b74f8b743e57afe82d8c
W="$ROOT/build-ios-toolchain-work"
OUT="$ROOT/build-ios-toolchain"
DL="$ROOT/build-toolchain/dl"
SRC="$ROOT/build-toolchain/llvm-project-$LLVM_VER.src"
JOBS="$(sysctl -n hw.ncpu)"

fetch() {  # url file sha256
  local url=$1 file=$2 sha=$3
  if [[ ! -f "$file" ]]; then
    curl -fL --retry 3 -o "$file.part" "$url"
    mv "$file.part" "$file"
  fi
  echo "$sha  $file" | shasum -a 256 -c - >/dev/null || { echo "$(basename "$file") does not match its checksum" >&2; exit 1; }
}

mkdir -p "$DL" "$W" "$OUT/iphoneos" "$OUT/LICENSES"
TAR="$DL/llvm-project-$LLVM_VER.src.tar.xz"
fetch "https://github.com/llvm/llvm-project/releases/download/llvmorg-$LLVM_VER/llvm-project-$LLVM_VER.src.tar.xz" "$TAR" "$LLVM_SHA256"
PARTS=(llvm clang lld cmake third-party libc libunwind/include LICENSE.TXT)
MISSING=()
for d in "${PARTS[@]}"; do [[ -e "$SRC/$d" ]] || MISSING+=("llvm-project-$LLVM_VER.src/$d"); done
if (( ${#MISSING[@]} )); then
  echo "== unpacking ${MISSING[*]##*/}"
  tar -xJf "$TAR" -C "$ROOT/build-toolchain" "${MISSING[@]}"
fi

COMMON=(-DCMAKE_BUILD_TYPE=Release -DLLVM_TARGETS_TO_BUILD=AArch64
  -DLLVM_ENABLE_ASSERTIONS=OFF -DLLVM_APPEND_VC_REV=OFF
  -DLLVM_ENABLE_ZLIB=OFF -DLLVM_ENABLE_ZSTD=OFF -DLLVM_ENABLE_LIBXML2=OFF
  -DLLVM_ENABLE_LIBEDIT=OFF -DLLVM_ENABLE_FFI=OFF -DLLVM_ENABLE_LIBPFM=OFF
  -DLLVM_ENABLE_CURL=OFF -DLLVM_ENABLE_HTTPLIB=OFF
  -DLLVM_INCLUDE_TESTS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF
  -DLLVM_INCLUDE_DOCS=OFF -DCLANG_INCLUDE_TESTS=OFF -DCLANG_INCLUDE_DOCS=OFF
  -DCLANG_ENABLE_STATIC_ANALYZER=OFF -DCLANG_ENABLE_ARCMT=OFF -DCLANG_PLUGIN_SUPPORT=OFF)

# What ships in the app holds no folder of this Mac (its user name): __FILE__ in LLVM's asserts
# and unreachables would name the source path, so map it to a neutral one.
MAP="-ffile-prefix-map=$ROOT=/ff7recomp -ffile-prefix-map=$HOME=/home"

echo "== the Mac's table generators (for cross-building)"
HOST="$W/host"
if [[ ! -x "$HOST/bin/clang-tblgen" ]]; then
  cmake -S "$SRC/llvm" -B "$HOST" -G "Unix Makefiles" "${COMMON[@]}" -DLLVM_ENABLE_PROJECTS=clang >/dev/null
  cmake --build "$HOST" -j "$JOBS" --target llvm-tblgen clang-tblgen llvm-min-tblgen >/dev/null
fi

echo "== clang and lld for iOS (libraries only)"
IOS="$W/iphoneos"
cmake -S "$SRC/llvm" -B "$IOS" -G "Unix Makefiles" "${COMMON[@]}" \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 -DCMAKE_MACOSX_BUNDLE=OFF \
  -DCMAKE_C_FLAGS="$MAP" -DCMAKE_CXX_FLAGS="$MAP" \
  -DLLVM_ENABLE_PROJECTS="clang;lld" \
  -DLLVM_HOST_TRIPLE=arm64-apple-ios17.0 -DLLVM_DEFAULT_TARGET_TRIPLE=arm64-apple-ios17.0 \
  -DLLVM_TABLEGEN="$HOST/bin/llvm-tblgen" -DCLANG_TABLEGEN="$HOST/bin/clang-tblgen" \
  -DLLVM_NATIVE_TOOL_DIR="$HOST/bin" \
  -DLLVM_ENABLE_BACKTRACES=OFF -DLLVM_ENABLE_CRASH_OVERRIDES=OFF \
  -DLLVM_BUILD_TOOLS=OFF -DLLVM_BUILD_UTILS=OFF -DLLVM_INCLUDE_UTILS=OFF \
  -DCLANG_BUILD_TOOLS=OFF -DLLD_BUILD_TOOLS=OFF >/dev/null
cmake --build "$IOS" -j "$JOBS" --target \
  clangFrontendTool clangCodeGen clangDriver clangOptions clangSerialization \
  lldMachO lldCommon clang-resource-headers >/dev/null

echo "== the entry points (ff7_toolchain.cpp, clang's cc1_main.cpp)"
OBJ="$W/obj"
mkdir -p "$OBJ"
CXX=(xcrun --sdk iphoneos clang++ -arch arm64 -miphoneos-version-min=17.0 -std=c++17 -O2
  -fno-rtti -fno-exceptions -fvisibility-inlines-hidden $MAP
  -D__STDC_CONSTANT_MACROS -D__STDC_FORMAT_MACROS -D__STDC_LIMIT_MACROS
  -I "$SRC/llvm/include" -I "$IOS/include" -I "$SRC/clang/include" -I "$IOS/tools/clang/include"
  -I "$SRC/lld/include" -I "$IOS/tools/lld/include")
"${CXX[@]}" -c "$ROOT/src/ios_builder/ff7_toolchain.cpp" -o "$OBJ/ff7_toolchain.o"
"${CXX[@]}" -c "$SRC/clang/tools/driver/cc1_main.cpp" -o "$OBJ/cc1_main.o"

echo "== one library"
# every LLVM, clang and lld library: the app's link takes only what the two entry points reach
libtool -static -no_warning_for_no_symbols -o "$OUT/iphoneos/libff7_toolchain.a" \
  "$OBJ/ff7_toolchain.o" "$OBJ/cc1_main.o" "$IOS"/lib/lib{LLVM,clang,lld}*.a 2>/dev/null
rm -rf "$OUT/clang-include"
cp -R "$IOS/lib/clang/${LLVM_VER%%.*}/include" "$OUT/clang-include"
cp "$SRC/LICENSE.TXT" "$OUT/LICENSES/LLVM.txt"

echo "== Capstone $CS_VER"
CSTAR="$DL/capstone-$CS_VER.tar.xz"
fetch "https://github.com/capstone-engine/capstone/releases/download/$CS_VER/capstone-$CS_VER.tar.xz" "$CSTAR" "$CS_SHA256"
rm -rf "$W/capstone-$CS_VER" "$W/capstone-ios"
tar -xJf "$CSTAR" -C "$W"
cmake -S "$W/capstone-$CS_VER" -B "$W/capstone-ios" -G "Unix Makefiles" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_SYSTEM_PROCESSOR=arm64 -DCMAKE_OSX_SYSROOT=iphoneos \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCAPSTONE_BUILD_MACOS_THIN=ON -DCMAKE_OSX_DEPLOYMENT_TARGET=17.0 \
  -DCMAKE_MACOSX_BUNDLE=OFF -DBUILD_SHARED_LIBS=ON -DBUILD_STATIC_LIBS=OFF \
  -DCMAKE_C_FLAGS="$MAP" \
  -DCAPSTONE_ARCHITECTURE_DEFAULT=OFF -DCAPSTONE_X86_SUPPORT=ON -DCAPSTONE_BUILD_TESTS=OFF \
  -DCAPSTONE_BUILD_CSTOOL=OFF -DCAPSTONE_INSTALL=OFF >/dev/null
cmake --build "$W/capstone-ios" -j "$JOBS" >/dev/null
cp "$W/capstone-ios/libcapstone.$CS_VER.dylib" "$OUT/iphoneos/libcapstone.dylib"
install_name_tool -id @rpath/capstone.framework/capstone "$OUT/iphoneos/libcapstone.dylib" 2>/dev/null
cp "$W/capstone-$CS_VER/LICENSE.TXT" "$OUT/LICENSES/Capstone.txt"

echo "== Python for iOS ($PY_TAG)"
PYTAR="$DL/$PY_FILE"
fetch "https://github.com/beeware/Python-Apple-support/releases/download/$PY_TAG/$PY_FILE" "$PYTAR" "$PY_SHA256"
rm -rf "$OUT/python"
mkdir -p "$OUT/python"
tar -xzf "$PYTAR" -C "$OUT/python" Python.xcframework VERSIONS
cp "$OUT/python/Python.xcframework/ios-arm64/Python.framework/LICENSE" "$OUT/LICENSES/Python.txt" 2>/dev/null \
  || find "$OUT/python" -maxdepth 6 -name 'LICENSE*' -print -quit | xargs -I{} cp {} "$OUT/LICENSES/Python.txt"

echo "$LLVM_VER capstone-$CS_VER python-$PY_TAG" > "$OUT/VERSION"
du -sh "$OUT/iphoneos/libff7_toolchain.a" "$OUT/iphoneos/libcapstone.dylib" "$OUT/python" "$OUT/clang-include"
