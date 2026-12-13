# The lift on the device (ff7_builder.mm runs this in the app's own Python): the Builder kit's
# lifter on the player's ff7_en, the same three steps as mac/builder/build_ipa.py lift().
#   argv: ondevice exe gen work log
#     ondevice  the app's ondevice folder (kit/, python/), next to Frameworks/ in the app
#     exe       the game program (the game folder's ff7_en.exe)
#     gen       where the lifted C goes (emptied first)
#     work      for the catalog and Capstone's links
#     log       the lifter's output
import gzip, os, runpy, shutil, sys, time, traceback

ondevice, exe, gen, work, logpath = sys.argv[1:6]
kit = os.path.join(ondevice, "kit")
bundle = os.path.dirname(ondevice)
log = open(logpath, "a", buffering=1)
old_out, old_err = sys.stdout, sys.stderr
sys.stdout = sys.stderr = log
try:
    # Capstone's Python layer loads its library from LIBCAPSTONE_PATH, by the name it expects for
    # the platform (on iOS sys.platform is "ios", and it looks for a .so)
    capdir = os.path.join(work, "capstone")
    os.makedirs(capdir, exist_ok=True)
    for name in ("libcapstone.dylib", "libcapstone.so"):
        link = os.path.join(capdir, name)
        if os.path.lexists(link):
            os.unlink(link)
        os.symlink(os.path.join(bundle, "Frameworks", "capstone.framework", "capstone"), link)
    os.environ["LIBCAPSTONE_PATH"] = capdir
    for p in (os.path.join(kit, "lift", "tools"), os.path.join(kit, "py")):
        if p not in sys.path:
            sys.path.insert(0, p)
    shutil.rmtree(gen, ignore_errors=True)
    os.makedirs(gen)
    catalog = os.path.join(work, "catalog.json")
    with open(catalog, "wb") as f:
        f.write(gzip.decompress(open(os.path.join(kit, "lift", "config", "catalog.json.gz"), "rb").read()))
    os.environ.update({"PCRECOMP": os.path.join(kit, "lift", "external", "pcrecomp"), "FF7_CATALOG": catalog,
                       "FF7_EXE": exe, "FF7_RETN_OUT": os.path.join(gen, "recomp_retn.c")})
    os.chdir(os.path.join(kit, "lift"))
    print(f"== lift: Python {sys.version.split()[0]}", flush=True)
    for script, args in (("run_lift.py", ["lift", exe, catalog, gen]), ("gen_extents.py", [gen]),
                         ("gen_retn_table.py", [])):
        path = os.path.join(kit, "lift", "tools", script)
        sys.argv = [path] + args
        t0 = time.perf_counter()
        rc = 0
        try:
            runpy.run_path(path, run_name="__main__")
        except SystemExit as e:
            rc = e.code or 0
        print(f"{script}: {rc} in {time.perf_counter() - t0:.1f} s", flush=True)
        if rc not in (0, None):
            raise SystemExit(f"the lift ({script}) stopped with {rc}")
except SystemExit:
    raise
except BaseException:
    traceback.print_exc()
    raise SystemExit(1)
finally:
    sys.stdout, sys.stderr = old_out, old_err
    log.close()
