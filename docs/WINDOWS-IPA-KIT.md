# FF7Recomp: build the IPA on Windows

This package contains the Windows-compatible kit and the standalone `build_ipa.py` script.
It does **not** contain the game, and it does not include the Windows Builder GUI.

## Requirements on Windows

- 64-bit Python 3.12.
- LLVM 23.1.6 for Windows. Install the official `LLVM-23.1.6-win64.exe` release into
  `C:\\Program Files\\LLVM`. The script looks there automatically.
- Your own installed **2026 Steam re-release** of FINAL FANTASY VII.

## Build

Extract this archive. Open PowerShell in the extracted folder and run:

```powershell
py -3.12 -I -B .\\build_ipa.py --kit .\\kit-windows `
  --game "C:\\Program Files (x86)\\Steam\\steamapps\\common\\FINAL FANTASY VII Steam Edition" `
  --out .\\FF7Recomp.ipa --work C:\\ff7w
```

Change `--game` if Steam installed the game elsewhere. Keep `--work` short because Windows
may enforce the 260-character path limit.

The IPA is intentionally built **without the game's data folder**. Install the IPA, launch
FF7Recomp, and use the app's game-folder import to copy your own Steam game data onto the device.

The IPA is unsigned; install/sign it with your normal iOS sideloading workflow.

## Notes

- The kit was built from the `feature/external-game-data` source branch.
- If the game check fails, verify the Steam game files and confirm that this is the 2026
  Steam re-release, not the 2013 edition.
- Build output and intermediate files are written under `C:\\ff7w`.
