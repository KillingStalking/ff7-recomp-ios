#!/bin/sh
# Fetch the engine core, FF7Recomp Core for Apple (eepykith/ff7recomp-core: the engine of
# FF7Recomp for Android with the Apple port), into external/ff7-recomp-core at the pinned
# commit. The tree is gitignored. It contains no game files.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
DEST="$ROOT/external/ff7-recomp-core"
URL=https://github.com/eepykith/ff7recomp-core.git
REV=76da6b69b4a301ad50947fc0744772ce0a3aff1c   # v1.1.3 + glow hook + touch battle menu + Android 2.0.14-2.0.27 fixes and catch-up + swapped-in enemies listed + Rufus stand-ins skipped + world map music slot through G2H + enemy dissolve + RetroAchievements sign-in + screen filters + command layout + HDR highlights + direct battle taps + RetroArch shaders + target flags + Limit targets + HDR from the start + Android 2.0.37-2.0.40 fixes (mod hext header writes, sound mods, save states across languages) + live area map + Sharpen + resume state + save states across builds + quicker resume + steady area map + frozen ATB fix + New Threat jump tables + area map hidden finds + Enemy Skills (v1.7.0) + battle music kept in save states (v1.7.1) + Neo Bahamut's ground + enemies above 65535 HP (v1.7.2) + area map levels (v1.8.0) + area map people and bodies + field music kept in battle states (v1.8.1) + Speed button 3x on or off (v1.8.2) + soundtrack mods' music and five FFNx 1.26 fixes (v1.8.3)
if [ ! -d "$DEST/.git" ]; then
  git init -q "$DEST"
  git -C "$DEST" remote add origin "$URL"
elif [ "$(git -C "$DEST" remote get-url origin)" != "$URL" ]; then
  git -C "$DEST" remote set-url origin "$URL"    # it was FF7Recomp for Android's before 0.5
fi
if [ "$(git -C "$DEST" rev-parse -q --verify HEAD || true)" != "$REV" ]; then
  git -C "$DEST" fetch -q --depth 1 origin "$REV"
  git -C "$DEST" checkout -q -f "$REV"
fi
echo "Engine core: $DEST @ $(git -C "$DEST" rev-parse --short HEAD)"
echo "Next: bash tools/setup_core.sh"
