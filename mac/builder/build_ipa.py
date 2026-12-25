#!/usr/bin/env python3
"""Build FF7Recomp.ipa from your own FINAL FANTASY VII on a Mac or a Windows PC: the game is
translated and compiled here because iOS cannot compile code on the phone.

The kit (tools/make_builder_kit.sh) carries no game code: the app already linked for iOS/iPadOS
(engine and launcher) without the game, and the lifter. This lifts your ff7_en to C, compiles
it with LLVM clang and links it with lld into the game's library
(Frameworks/libff7_guest.dylib), and packs the app and that library into an unsigned IPA. Game data is imported separately by the app
from Files or iCloud Drive, then copied into its writable Application Support folder. Nothing here needs macOS: the same script runs on Windows with
clang.exe and lld.exe (pack_ipa writes the IPA with Python's zipfile, with Unix file modes).

    python3 build_ipa.py --kit KIT --game "/path/FINAL FANTASY VII Steam Edition" --out FF7Recomp.ipa

Prints "STEP i/n text", "PROGRESS f" (0..1 of the whole build) and "ERROR text" lines for the
FF7Recomp Builder app. Needs no Xcode: clang and ld64.lld come with the Builder (--toolchain;
on Windows, an LLVM install such as "C:\\Program Files\\LLVM").
Runs on the Builder's own Python 3.12 (tools/fetch_python.sh), started with -I -B.

The IPA holds game code built from your copy, but no game data. On first launch, import the
separate game folder in FF7Recomp. Keep copyrighted game data separate and do not redistribute it.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import gzip
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path

EXE_SHA1 = "ac306ae92615af75ff36bba6347c67ca1284151d"   # ff7/resources/ff7_1.02/ff7_en (1.02 US)
LANGS = ("en", "fr", "de", "es")
STEPS = [
    ("Checking your game folder", 0.01),
    ("Lifting ff7_en to C", 0.10),
    ("Compiling the game for iOS/iPadOS", 0.55),
    ("Linking the game", 0.07),
    ("Packing the app without game data", 0.27),
]
WHICH = ("Pick the main FINAL FANTASY VII folder as Steam installs it today (\"FINAL FANTASY VII Steam "
         "Edition\", the one with ff7 inside), not ff7/workingdir. No patch or older version is needed; "
         "patched game files are not supported.")


class BuildError(Exception):
    pass


class Progress:
    def __init__(self) -> None:
        self.index = -1
        self.base = 0.0

    def step(self, i: int) -> None:
        if self.index >= 0:
            self.base += STEPS[self.index][1]
        self.index = i
        print(f"STEP {i + 1}/{len(STEPS)} {STEPS[i][0]}", flush=True)
        self.part(0)

    def part(self, f: float) -> None:
        print(f"PROGRESS {min(1.0, self.base + STEPS[self.index][1] * max(0.0, min(1.0, f))):.4f}", flush=True)


def log(text: str) -> None:
    print(text, flush=True)


def run(cmd: list, **kw) -> subprocess.CompletedProcess:
    r = subprocess.run([str(c) for c in cmd], capture_output=True, text=True, encoding="utf-8",
                       errors="replace", **kw)
    if r.returncode != 0:
        tail = (r.stderr or r.stdout).strip().splitlines()[-8:]
        raise BuildError(f"{Path(str(cmd[0])).name} failed:\n" + "\n".join(tail))
    return r


def sha1(path: Path) -> str:
    h = hashlib.sha1()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


# ---------------------------------------------------------------- 1. the toolchain, the folder

GUEST_DYLIB = "libff7_guest.dylib"     # the game, in the app's Frameworks folder


WINDOWS = os.name == "nt"
EXE = ".exe" if WINDOWS else ""


def toolchain(given: Path | None, kit: Path) -> dict:
    """LLVM clang and ld64.lld: the Builder's own (Resources/toolchain, or toolchain beside the
    kit on Windows), or a given folder with bin/clang and bin/ld64.lld. Homebrew's llvm and lld
    do for development on a Mac, LLVM's Windows install on Windows. Where there is only lld
    (Windows installs may have lld.exe and no ld64.lld.exe), it runs as ld64.lld with
    -flavor darwin. xc["lld"] is the command, a list."""
    if given:
        places = [given]
    elif WINDOWS:
        places = [kit.parent / "toolchain", Path(os.environ.get("ProgramFiles", r"C:\Program Files")) / "LLVM"]
    else:
        places = [kit.parent / "toolchain", Path("/opt/homebrew/opt/llvm")]
    for base in places:
        clang = base / "bin" / ("clang" + EXE)
        lld = None
        for c in (base / "bin" / ("ld64.lld" + EXE), Path("/opt/homebrew/bin/ld64.lld")):
            if c.is_file():
                lld = [str(c)]
                break
        if lld is None and (base / "bin" / ("lld" + EXE)).is_file():
            lld = [str(base / "bin" / ("lld" + EXE)), "-flavor", "darwin"]
        if clang.is_file() and lld:
            return {"clang": str(clang), "lld": lld}
    raise BuildError("The Builder's compiler is missing (its toolchain folder): download FF7Recomp Builder again.")


def install_root(picked: Path) -> Path:
    def has(base: Path) -> bool:
        return (base / "ff7/resources/ff7_1.02/ff7_en").is_file() and (base / "ff7/workingdir/data/field").is_dir()
    if has(picked):
        return picked
    if picked.name.lower() == "ff7" and has(picked.parent):
        return picked.parent
    raise BuildError("That folder does not hold the game. " + WHICH)


# ---------------------------------------------------------------- 2. the lift

def lifter(kit: Path, script: str, args: list, env: dict) -> None:
    """Runs one of the kit's lifter scripts on this python3 with the kit's modules
    (capstone, pefile) and the lifter's own folder first on the path."""
    path = str(kit / "lift" / "tools" / script)
    boot = ("import runpy, sys; sys.path[:0] = list(%r); sys.argv = [%r] + %r; "
            "runpy.run_path(%r, run_name='__main__')") % ((str(kit / "py"), str(kit / "lift" / "tools")), path,
                                                          [str(a) for a in args], path)
    full = dict(os.environ, **env)
    r = subprocess.run([sys.executable, "-I", "-B", "-c", boot], capture_output=True, text=True, env=full,
                       cwd=str(kit / "lift"))
    if r.returncode != 0:
        tail = (r.stderr or r.stdout).strip().splitlines()[-8:]
        raise BuildError(f"the lift ({script}) failed:\n" + "\n".join(tail))


def lift(kit: Path, exe: Path, work: Path, prog: Progress) -> Path:
    gen = work / "gen"
    stamp = work / "lift.stamp"
    stamp_file = kit / "LIFT_VERSION" if (kit / "LIFT_VERSION").is_file() else kit / "VERSION"
    want = stamp_file.read_text().strip() + " " + EXE_SHA1
    if (gen / "lift_stats.json").is_file() and stamp.is_file() and stamp.read_text().strip() == want:
        log("already lifted (same kit, same exe)")
        return gen
    shutil.rmtree(gen, ignore_errors=True)
    gen.mkdir(parents=True)
    catalog = work / "catalog.json"
    catalog.write_bytes(gzip.decompress((kit / "lift" / "config" / "catalog.json.gz").read_bytes()))
    env = {"PCRECOMP": str(kit / "lift" / "external" / "pcrecomp"), "FF7_CATALOG": str(catalog),
           "FF7_EXE": str(exe), "FF7_RETN_OUT": str(gen / "recomp_retn.c")}
    lifter(kit, "run_lift.py", ["lift", exe, catalog, gen], env)
    prog.part(0.8)
    lifter(kit, "gen_extents.py", [gen], env)
    lifter(kit, "gen_retn_table.py", [], env)
    stamp.write_text(want)
    return gen


# ---------------------------------------------------------------- 3. compile, 4. link

def compile_game(kit: Path, gen: Path, work: Path, xc: dict, prog: Progress) -> Path:
    """Compiles the lift into work/obj; returns that folder."""
    obj = work / "obj"
    flags = (kit / "compile.args").read_text().split("\n")
    flags = [f.replace("@KIT@", str(kit)).replace("@GEN@", str(gen))
             for f in flags if f.strip()]
    # objects from another compiler or other flags (an older Builder used Xcode's) are redone
    stamp = work / "obj.stamp"
    want = run([xc["clang"], "--version"]).stdout.split("\n")[0] + "\n" + " ".join(flags)
    if not stamp.is_file() or stamp.read_text() != want:
        shutil.rmtree(obj, ignore_errors=True)
    obj.mkdir(exist_ok=True)
    stamp.write_text(want)
    sources = sorted(gen.glob("recomp_*.c"))
    if not sources:
        raise BuildError("the lift wrote no C files")
    sources.sort(key=lambda p: -p.stat().st_size)          # the big ones first
    done = [0]

    def one(src: Path) -> None:
        out = obj / (src.name + ".o")
        if out.is_file() and out.stat().st_mtime >= src.stat().st_mtime:
            return
        part = out.with_suffix(".o.part")
        run([xc["clang"]] + flags + ["-o", part, "-c", src])
        part.replace(out)

    with concurrent.futures.ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as pool:
        for f in concurrent.futures.as_completed([pool.submit(one, s) for s in sources]):
            f.result()
            done[0] += 1
            prog.part(done[0] / len(sources))
    # the state the lifted code reads on every call and memory access lives beside it
    glob_o = obj / "ff7_guest_globals.o"
    plain = [f for i, f in enumerate(flags)                 # without the forced runtime header,
             if f != "-include" and (i == 0 or flags[i - 1] != "-include")]   # whose weak copies it replaces
    # -fno-common: real definitions, so they win over the header's weak ones in the link
    run([xc["clang"]] + plain + ["-fno-common", "-o", glob_o, "-c", kit / "guest" / "ff7_guest_globals.c"])
    return obj


# The game's library: its code and state, with the engine functions it calls looked up in the
# app when it loads (kit/guest/imports.txt), and everything the app reads from it required
# (kit/guest/exports.txt, what the kit's app was linked against).
def link_guest(kit: Path, obj: Path, work: Path, xc: dict) -> Path:
    lib = work / GUEST_DYLIB
    for old in (lib, work / "libff7_guest.a", work / "FF7RecompBundled"):    # and what 0.3 left
        if old.exists():
            old.unlink()
    # ff7_guest_globals.o last: it has an empty __text, and first it would sit at the same address
    # as sub_00401000, two unwind entries that lld orders differently on a Mac and on Windows
    # (with the empty one second, sub_00401000 loses its unwind info). Last, it falls on the end
    # of __text, so both hosts link the same library, byte for byte.
    objs = sorted(obj.glob("*.o"), key=lambda o: (o.name == "ff7_guest_globals.o", o.name))
    (work / "guest.list").write_text("\n".join(str(o) for o in objs) + "\n")
    args = ["-arch", "arm64", "-platform_version", "ios", "17.0", "17.0", "-dylib",
            "-install_name", "@rpath/" + GUEST_DYLIB, "-filelist", str(work / "guest.list"),
            str(kit / "guest" / "libSystem.tbd"), "-o", str(lib)]
    for s in (kit / "guest" / "imports.txt").read_text().split():
        args += ["-U", s]
    for s in (kit / "guest" / "exports.txt").read_text().split():
        args += ["-u", s]
    run(xc["lld"] + args)
    return lib


# ---------------------------------------------------------------- 5. the app, 6. the IPA

def patch_window_bin(data: bytes) -> bytes | None:
    """The dialog font fix (tools/fix_font_widths.py): M, W, m, w 11 pixels wide, not 8."""
    import struct
    at = 0
    for _ in range(2):
        if at + 6 > len(data):
            return None
        at += 6 + struct.unpack_from("<H", data, at)[0]
    if at + 6 > len(data):
        return None
    csize = struct.unpack_from("<H", data, at)[0]
    if at + 6 + csize > len(data):
        return None
    widths = bytearray(gzip.decompress(data[at + 6:at + 6 + csize]))
    wide = (0x2D, 0x37, 0x4D, 0x57)
    if max(wide) >= len(widths):
        return None
    changed = False
    for c in wide:
        if widths[c] & 31 == 8:
            widths[c] = (widths[c] & 0xE0) | 11
            changed = True
    if not changed:
        return None
    packed = gzip.compress(bytes(widths), compresslevel=9, mtime=0)
    if len(packed) > 0xFFFF:
        return None
    return data[:at] + struct.pack("<H", len(packed)) + data[at + 2:at + 6] + packed + data[at + 6 + csize:]


MACHO_MAGIC = (b"\xcf\xfa\xed\xfe", b"\xce\xfa\xed\xfe", b"\xfe\xed\xfa\xcf", b"\xfe\xed\xfa\xce",
               b"\xca\xfe\xba\xbe")
CHUNK = 1 << 20


def is_macho(path: Path) -> bool:
    with open(path, "rb") as f:
        return f.read(4) in MACHO_MAGIC


def ipa_entries(kit: Path, guest: Path) -> list:
    """The IPA contains the launcher, engine and lifted game-code library only.
    The player's data/ folder is deliberately omitted: GameFiles.importFolder in the
    iOS app imports it separately into Application Support/FF7Recomp/game."""
    app = "Payload/FF7RecompBundled.app"
    out = [("Payload", None, None), (app, None, None)]
    kit_app = kit / "app" / "FF7RecompBundled.app"
    for root, dirs, files in os.walk(kit_app):
        dirs.sort()
        rel = Path(root).relative_to(kit_app)
        for d in dirs:
            out.append((f"{app}/{(rel / d).as_posix()}", None, None))
        for f in sorted(files):
            if f == ".DS_Store" or f.startswith("._"):
                continue
            out.append((f"{app}/{(rel / f).as_posix()}", Path(root) / f, None))
    if not (kit_app / "Frameworks").is_dir():
        out.append((f"{app}/Frameworks", None, None))
    out.append((f"{app}/Frameworks/{GUEST_DYLIB}", guest, None))
    return out

def pack_ipa(entries: list, out: Path, prog: Progress) -> None:
    """The unsigned IPA: a zip of Payload/FF7RecompBundled.app, written by Python on a Mac and on
    Windows alike. Each entry carries Unix modes (made on Unix, 755 for Mach-O programs and
    libraries, 644 for the rest, 755 folders), as ditto wrote them, since Windows has none to
    give and an app whose program isn't executable won't start. No extended attributes or
    AppleDouble files go in (they would break the app's signature). Zip64 where needed; the
    lightest deflate, as ditto's --zlibCompressionLevel 1."""
    out.parent.mkdir(parents=True, exist_ok=True)
    tmp = out.with_name(out.name + ".part")
    if tmp.exists():
        tmp.unlink()
    total = sum(len(d) if d is not None else (p.stat().st_size if p is not None else 0) for _, p, d in entries) or 1
    done = 0
    shown = 0
    with zipfile.ZipFile(tmp, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=1,
                         allowZip64=True, strict_timestamps=False) as z:
        for name, path, data in entries:
            if path is None and data is None:
                info = zipfile.ZipInfo(name + "/", date_time=time.localtime()[:6])
                info.create_system = 3
                info.external_attr = (0o40755 << 16) | 0x10
                info.compress_type = zipfile.ZIP_STORED
                z.writestr(info, b"")
                continue
            info = zipfile.ZipInfo.from_file(path, name, strict_timestamps=False)
            info.create_system = 3
            info.compress_type = zipfile.ZIP_DEFLATED
            if hasattr(info, "compress_level"):      # Python 3.13 and later
                info.compress_level = 1
            else:                                    # 3.12, the Builder's
                info._compresslevel = 1
            mode = 0o755 if is_macho(path) else 0o644
            info.external_attr = (0o100000 | mode) << 16
            if data is not None:
                info.file_size = len(data)
                with z.open(info, "w", force_zip64=len(data) > 0x7FFFFFFF) as w:
                    w.write(data)
                done += len(data)
            else:
                size = path.stat().st_size
                with open(path, "rb") as r, z.open(info, "w", force_zip64=size > 0x7FFFFFFF) as w:
                    while True:
                        block = r.read(CHUNK)
                        if not block:
                            break
                        w.write(block)
                        done += len(block)
            if done - shown >= 32 * CHUNK:
                shown = done
                prog.part(done / total)
    tmp.replace(out)


# ---------------------------------------------------------------- the build

def build(kit: Path, game: Path, out: Path, work: Path, tools: Path | None = None) -> None:
    prog = Progress()
    started = time.time()
    prog.step(0)
    xc = toolchain(tools, kit)
    install = install_root(game.expanduser())
    got = sha1(install / "ff7/resources/ff7_1.02/ff7_en")
    if got != EXE_SHA1:
        raise BuildError(f"This folder's ff7_en (SHA-1 {got[:12]}…) is patched or from another release (such as "
                         f"the 2013 Steam version); FF7Recomp is made from the one in the 2026 Steam re-release "
                         f"(ff7/resources/ff7_1.02). Verify the "
                         f"game's files in Steam, then try again. {WHICH}")
    log(f"game: {install}")
    log(f"compiler: {xc['clang']}")
    work.mkdir(parents=True, exist_ok=True)

    prog.step(1)
    gen = lift(kit, install / "ff7/resources/ff7_1.02/ff7_en", work, prog)
    prog.step(2)
    obj = compile_game(kit, gen, work, xc, prog)
    prog.step(3)
    guest = link_guest(kit, obj, work, xc)
    prog.step(4)
    shutil.rmtree(work / "Payload", ignore_errors=True)    # what Builders before 0.6 copied first
    pack_ipa(ipa_entries(kit, guest), out, prog)
    prog.part(1)
    log(f"DONE {out}")
    log(f"built in {int(time.time() - started) // 60} min {int(time.time() - started) % 60} s, "
        f"{out.stat().st_size / 1e9:.2f} GB")


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--kit", type=Path, required=True)
    p.add_argument("--game", type=Path, required=True, help="the FINAL FANTASY VII Steam Edition folder")
    p.add_argument("--out", type=Path, required=True, help="the IPA to write")
    p.add_argument("--work", type=Path, help="build folder (default: a folder next to the IPA)")
    p.add_argument("--toolchain", type=Path, help="folder with bin/clang and bin/ld64.lld (or bin/lld; .exe on Windows)")
    a = p.parse_args(argv)
    work = a.work or a.out.parent / ".ff7recomp-build"
    try:
        build(a.kit.resolve(), a.game, a.out.resolve(), work.resolve(), a.toolchain)
        return 0
    except BuildError as e:
        print(f"ERROR {e}", flush=True)
        return 1
    except Exception as e:      # keep the app informed whatever happens
        print(f"ERROR {type(e).__name__}: {e}", flush=True)
        return 1


if __name__ == "__main__":
    sys.exit(main())
