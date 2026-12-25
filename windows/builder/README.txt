FF7Recomp Builder for Windows @VERSION@
=====================================

Builds FF7Recomp.ipa, FINAL FANTASY VII for iPhone and iPad, from your own copy of the 2026 Steam
re-release of the game. The 2013 Steam version of FINAL FANTASY VII doesn't work. The Builder
contains no game code and no game files. The IPA it makes holds the game built from your copy and
your game files: it is for your own devices only. Never share it.

1. Install FINAL FANTASY VII (the 2026 re-release) from Steam on this PC (unpatched: if you use 7th
   Heaven or other mods, verify the game's files in Steam first).
2. Double-click "FF7Recomp Builder.exe". If SmartScreen shows "Windows protected your PC",
   choose More info, then Run anyway.
3. The Builder finds the game in your Steam libraries (or choose the "FINAL FANTASY VII Steam
   Edition" folder). Click Build FF7Recomp.ipa and pick where to save it: it translates and
   compiles the game for iOS/iPadOS and writes the IPA. The first build takes a few minutes and
   needs about 5 GB free; the IPA is about 3 GB.
4. Sideload FF7Recomp.ipa with Sideloadly or AltStore (AltServer for Windows), and keep the
   com.apple.developer.kernel.extended-virtual-addressing entitlement when it is re-signed.

Steam Cloud and achievements: FF7Recomp on your iPhone can sync your saves with Steam Cloud and
unlock your FF7 achievements on Steam. Click "Steam Cloud Sync and Achievements Login…", sign
the Builder in once by scanning its QR code in the Steam app on your phone (Steam Guard, Scan
a QR code), then scan the code it shows from FF7Recomp on the iPhone (Settings, Achievements, Scan
the Code from the Builder). The sign-in is kept for your Windows user only, in
%LOCALAPPDATA%\\FF7Recomp Builder\\steam-sign-in.dat.

Its working files are in %LOCALAPPDATA%\\FF7Recomp Builder\\work (kept so the next build is quicker;
safe to delete).

From the command line (the same build, the IPA in this folder):
    powershell -ExecutionPolicy Bypass -File builder\\build.ps1 [-Game <folder>] [-Out <file.ipa>]

Updates are checked against this fork's GitHub Releases. The Windows release asset must be named
FF7Recomp-Builder-Windows-<version>.zip (for example, FF7Recomp-Builder-Windows-0.5.5.zip).

Releases and source: https://github.com/KillingStalking/ff7-recomp-ios

FF7Recomp for iOS is GPL-3.0. The Builder uses LLVM's clang and lld (Apache 2.0 with LLVM
exceptions, builder\\toolchain\\LICENSE.TXT), CPython (PSF licence, builder\\python\\LICENSE.txt),
Capstone, pefile, SteamKit2 (LGPL-2.1), QRCoder (MIT) and .NET (MIT). Not affiliated with or
endorsed by Square Enix. FINAL FANTASY is a trademark of Square Enix.
