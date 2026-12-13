# Building FF7Recomp for iOS from source

For players, the [release](https://github.com/eepykith/ff7-recomp-ios/releases) has FF7Recomp
Builder ready to use (see the README). This page is for working on FF7Recomp itself: setting up
the core, running the game on the Mac and in the iOS simulator, and making the builder.

You need a Mac with Apple silicon, Xcode, your Steam copy of FINAL FANTASY VII (the Steam Edition
layout, as Steam installs it today), and:

```bash
brew install cmake llvm xcodegen rustup
python3 -m pip install --user capstone pefile    # the lifter's modules
```

Rust builds librashader, which runs RetroArch shader presets. Once, after installing rustup:

```bash
"$(brew --prefix rustup)/bin/rustup" default stable
"$(brew --prefix rustup)/bin/rustup" target add aarch64-apple-ios aarch64-apple-ios-sim
```

## 1. Set up the core

The engine is [FF7Recomp Core for Apple](https://github.com/eepykith/ff7recomp-core), the Apple fork of
FF7Recomp for Android's C/C++ core (the lifter's runtime, the Win32 shims, FFNx, bgfx).
It lives in `external/` (never committed); these scripts fetch a pinned copy and set it up:

```bash
bash tools/fetch_core.sh     # the engine core (eepykith/ff7recomp-core), pinned
bash tools/setup_core.sh     # its dependencies, FFNx transforms and Apple patches
```

## 2. Import and lift your game

```bash
CORE=external/ff7-recomp-core
STEAM="$HOME/Library/Application Support/Steam/steamapps/common/FINAL FANTASY VII Steam Edition"
python3 -I "$CORE/tools/import_game.py" "$STEAM"

mkdir -p "$CORE/analysis"
gunzip -c "$CORE/config/catalog.json.gz" > "$CORE/analysis/catalog.json"
python3 -I "$CORE/tools/run_lift.py" lift "$CORE/game/ff7_en.exe" \
  "$CORE/analysis/catalog.json" "$CORE/generated/recomp"
python3 -I "$CORE/tools/gen_extents.py" "$CORE/generated/recomp"
python3 -I "$CORE/tools/gen_retn_table.py"
```

Then make the `game/` folder the Mac and simulator builds run from (gitignored), with the Metal
shaders and FFNx's settings:

```bash
mkdir -p game
ln -sfn "$PWD/$CORE/game/data" game/data
ln -sfn "$PWD/$CORE/game/ff7_en.exe" game/ff7_en.exe
cp "$CORE/external/FFNx/misc/FFNx.toml" game/FFNx.toml
make -C "$CORE/external/bgfx" shaderc
bash tools/compile_shaders_metal.sh          # writes game/shaders
python3 -I tools/fix_font_widths.py game     # dialog font widths in the current Steam files
```

`fix_font_widths.py` patches `data/lang-{en,fr,de,es}/kernel/window.bin` in place, as the Android
installer does: the current Steam files give M, W, m and w 8 pixels where the font draws them 11
wide, so dialog runs them into the next letter. It is idempotent; `--check` only reports.
FF7Recomp Builder and the app's folder import apply it themselves.

## 3. Build FFmpeg (movies)

```bash
bash tools/build_ffmpeg_apple.sh macos-arm64     # also: ios-simulator, ios-device, macos-x86_64
```

FFmpeg n9.0.2 (FFNx's version) as static libraries for that target. Build it before configuring
the matching build folder; without it FFNx uses movie stubs and movies end at once.

## 4. Run on the Mac

The quickest way to debug the engine:

```bash
cmake -S . -B build-metal-arm64 -DFF7_BUNDLE_GAME=ON -DFF7_PLATFORM=mac \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DFF7_BASED_MEMORY=ON
cmake --build build-metal-arm64 -j --target ffnx ff7_core ff7_platform
FF7_BUILD_DIR=$PWD/build-metal-arm64 bash tools/darwin_link_metal_boot.sh
FF7_QUICKBOOT=title ./build-metal-arm64/ff7_metal_boot game
```

`FF7_QUICKBOOT=title` (or `newgame`) skips ahead; leave it out to play from the intro.

## 5. Run in the iOS simulator

```bash
bash tools/build_ios_core.sh simulator          # -> build-ios-sim/libff7_bundle.a
bash tools/stage_ffnx_runtime.sh                # FFNx's shaders and settings for the app
cd ios && xcodegen generate
xcodebuild -scheme FF7RecompBundled -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath ../build-ios-dd build
xcrun simctl install booted ../build-ios-dd/Build/Products/Debug-iphonesimulator/FF7RecompBundled.app
bash ../tools/ios_sim_link_game.sh              # the app's game folder -> ../game
SIMCTL_CHILD_FF7_QUICKBOOT=title xcrun simctl launch --console-pty booted com.ff7recomp.ios
```

The engine's log prints in the terminal. Useful environment variables (`SIMCTL_CHILD_` on the
simulator): `FF7_QUICKBOOT=title|newgame`, `FF7_TOUCHPAD=1` (show the touch pad even with a
controller connected), `FF7_DSOUND_STATS=1` (sound mixer statistics).

The `FF7Recomp` scheme is the launcher alone, without the game; its unit tests run with Cmd-U in
Xcode (`ios/FF7Recomp.xcodeproj`).

## 6. Make FF7Recomp Builder

```bash
bash tools/build_ffmpeg_apple.sh ios-device
bash tools/build_toolchain.sh                   # once: clang + ld64.lld -> build-builder/toolchain
bash tools/fetch_python.sh                      # once: universal Python -> build-builder/python
bash tools/make_builder_kit.sh                  # the kit -> build-builder/kit
bash tools/package_builder.sh 0.3.7             # -> build-builder/release/FF7Recomp-Builder-Mac-0.3.7.zip
```

The Builder needs no Xcode on the player's Mac; making it here does.

- **The kit** is everything the iOS app needs except the game: the app already linked (engine
  built without the lift, `FF7_NO_GUEST`, and the launcher) against a stub of the game's library,
  the lifter, our minimal C headers ([`src/guest/libc`](../src/guest/libc)) and `libSystem` stub,
  and the game library's own state ([`src/guest/ff7_guest_globals.c`](../src/guest/ff7_guest_globals.c)).
- **The toolchain** is clang and ld64.lld built from LLVM's source release (checked by SHA-256),
  universal, with AArch64 as the only target (about an hour, once).
- **Python** is two pinned python-build-standalone builds merged into one universal install.

The scripts refuse to finish if the kit or the app holds lifted game code, game files or paths of
the build Mac, so the Builder can be shared.

[`mac/builder/build_ipa.py`](../mac/builder/build_ipa.py) is the Builder's whole pipeline and
runs on its own too (`--toolchain` defaults to the Builder's own, then Homebrew's llvm and lld):

```bash
build-builder/python/bin/python3 -I -B mac/builder/build_ipa.py --kit build-builder/kit \
  --toolchain build-builder/toolchain \
  --game "<FINAL FANTASY VII Steam Edition folder>" --out FF7Recomp.ipa
```

It lifts the game to C, compiles it with clang against the kit's headers, links it with lld into
`Frameworks/libff7_guest.dylib`, and packs the app with your game files into the IPA with
Python's `zipfile` (Unix file modes set, Zip64), reading the game folder directly: no copy of the
game is made first and no macOS tool (`cp -c`, `xattr`, `ditto`) is used.

### FF7Recomp Builder for Windows

The Windows Builder is a zip made on the Mac after the kit, from pinned downloads checked by
SHA-256 (LLVM 23.1.6's Windows release for `clang.exe` and `ld64.lld.exe`, python-build-standalone
3.12.16 for Windows, capstone's Windows wheel matched to the kit's own capstone), plus the
Builder's window, a .NET 10 Windows Forms app in [`windows/builder/app`](../windows/builder/app)
that `dotnet publish` builds on the Mac as one `win-x64` exe carrying its own .NET runtime
(players install nothing). The Mac needs a .NET SDK, 10 or later, once (`brew install --cask dotnet-sdk`;
the packager also finds one in `~/.dotnet` that isn't on `PATH`);
`--app` takes an exe built elsewhere instead.

```bash
bash tools/make_builder_kit.sh
python3 tools/package_builder_windows.py 0.5.5   # -> build-builder/release/FF7Recomp-Builder-Windows-0.5.5.zip
```

It holds `FF7Recomp Builder.exe` (players double-click it), `README.txt`, and `builder\` with the
kit, the compiler, Python, `build_ipa.py` and `build.ps1` (the same build from the command line,
from [`windows/builder`](../windows/builder)). The window looks like the Mac Builder's: it finds
the game in the player's Steam libraries (or they choose the folder), checks `ff7_en`, asks where
to save `FF7Recomp.ipa`, and runs `build_ipa.py` with a progress bar, Stop and a log. It
remembers the game folder in `%LOCALAPPDATA%\FF7Recomp Builder\game.txt`; the build's work folder
is `%LOCALAPPDATA%\FF7Recomp Builder\work`. Its "Steam Cloud Sync and Achievements Login…" is the Mac
Builder's: a Steam QR sign-in (SteamKit2) whose refresh token is kept with Windows' data protection
(`steam-sign-in.dat` there), then the same `FF7RECOMP-STEAM1:` code for the iPhone app to scan.
Windows has no Steam download: players install the game with Steam. Attach the zip to the release next to the Mac one.

### On Windows by hand

`build_ipa.py` runs on Windows too: nothing it does needs macOS or an Apple SDK. The kit is still
made on the Mac, then given capstone's Windows library:

```bash
bash tools/make_builder_kit.sh
bash tools/make_windows_kit.sh          # -> build-builder/kit-windows
```

Copy `build-builder/kit-windows` and `mac/builder/build_ipa.py` to the PC. There, install
[Python 3.12](https://www.python.org/downloads/windows/) (64-bit) and LLVM 23.1.6, the same
version as the Builder's compiler (`LLVM-23.1.6-win64.exe` from
[LLVM's releases](https://github.com/llvm/llvm-project/releases/tag/llvmorg-23.1.6), into
`C:\Program Files\LLVM`, the default; `build_ipa.py` looks there). Then, in PowerShell:

```powershell
py -3.12 -I -B build_ipa.py --kit kit-windows `
  --game "C:\Program Files (x86)\Steam\steamapps\common\FINAL FANTASY VII Steam Edition" `
  --out FF7Recomp.ipa --work C:\ff7w
```

`--toolchain` takes another LLVM folder (`bin\clang.exe` and `bin\ld64.lld.exe` or `bin\lld.exe`).
Keep `--work` short: Windows paths stop at 260 characters. If the compile step is slow, Windows
Defender scanning every file the build writes is the likely cause; an exclusion for the work
folder helps.

The check that the PC builds the same game as the Mac: the game library from each, built from
the same game files and kit version, should be byte-identical.

```powershell
certutil -hashfile C:\ff7w\libff7_guest.dylib SHA256
```

```bash
shasum -a 256 "$HOME/Library/Caches/FF7Recomp Builder/work/libff7_guest.dylib"   # the Mac Builder's
```

## 7. Make the app that builds the game on the device

From 1.0 each release also carries `FF7Recomp-X.ipa`, the `FF7RecompOnDevice` target: the launcher
and engine with clang, lld and Python inside, and no game. It downloads the player's game from
Steam, lifts it with the kit's lifter, compiles and links it on the device, and signs the library
with the player's own certificate (`src/ios_builder`). The kit is the Builder's, so step 6 comes
first.

```bash
bash tools/build_ios_toolchain.sh               # once: clang, lld, Capstone, Python for iOS -> build-ios-toolchain (about 40 minutes)
bash tools/make_builder_kit.sh                  # as in step 6
bash tools/package_ondevice_app.sh 1.0          # -> build-builder/release/FF7Recomp-1.0.ipa and FF7Recomp-source.json
```

- **The IPA** is unsigned; the player's app store signs it. The packager refuses if it holds
  lifted code, game files or the game's functions.
- **`FF7Recomp-source.json`** is FF7Recomp's repo for app stores (AltStore's source format). Players
  add `https://github.com/eepykith/ff7-recomp-ios/releases/latest/download/FF7Recomp-source.json`
  once; GitHub sends that address to the newest release's copy, so each release needs one.
- **The kit's `VERSION`** goes in the app. A game built on the device for another `VERSION` isn't
  loaded, and Game setup asks the player to build again; a new `LIFT_VERSION` means a new lift too.

At release, upload both files with the Builder zips:

```bash
gh release create v1.0 build-builder/release/FF7Recomp-Builder-Mac-1.0.zip \
  build-builder/release/FF7Recomp-Builder-Windows-1.0.zip \
  build-builder/release/FF7Recomp-1.0.ipa build-builder/release/FF7Recomp-source.json \
  --notes-file docs/releases/v1.0.md
```

## How it fits together

- **Based guest memory.** The game's 32-bit memory lives in a 4 GB-aligned window at
  `g_mem_base`, because iOS (and native arm64 macOS) can't map anything below 4 GB.
  [`tools/based_memory_port.py`](../tools/based_memory_port.py) converts the host code for this.
- **Rendering.** FFNx draws through bgfx's Metal backend into the app's `CAMetalLayer`
  ([`src/ios/FF7MetalView.mm`](../src/ios/FF7MetalView.mm)); a change of surface size (rotation,
  folding) resets FFNx's swap chain.
- **The app** (`ios/`, an XcodeGen spec) has two targets: `FF7Recomp` is the launcher alone,
  `FF7RecompBundled` links the whole core. Both have the bundle ID `com.ff7recomp.ios`.
- More engine notes: [`P1_METAL.md`](P1_METAL.md).

## Layout

```
ios/              SwiftUI app: launcher, setup, mods, play view, touch pad, status panel
src/platform/     Shared C host API (ff7_host_*, ff7_platform_*)
src/ios/          Metal view, game thread, status panel bridge
src/ios_mods/     Unpacking mod downloads (zip; 7z with the core's un7z.c)
src/mac/          Mac Metal window (the Mac runner)
mac/builder/      FF7Recomp Builder (Mac app) and build_ipa.py
windows/builder/  FF7Recomp Builder for Windows: its window (app/, .NET), build.ps1, README (tools/package_builder_windows.py packs them)
src/guest/        The game library's own state, C headers and libSystem stub (Builder)
tools/            Setup, overlay, build, kit, packaging and icon scripts
patches/          Apple patches applied on top of the engine core
cmake/            CMake glue for the engine core on Apple
docs/             Build notes, engine notes, release notes, screenshots
```
