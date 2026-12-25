<p align="center">
  <img src="docs/media/hero-banner.png" alt="FF7Recomp for iOS: FINAL FANTASY VII on iPhone and iPad, running natively. Rebuilt for ARM64 and Metal from your own Steam copy. Made for iPhone Duo. The app icon, green Materia under an orange meteor, over a Midgar skyline and starfield" width="100%">
</p>

<h1 align="center">FF7Recomp for iOS</h1>

<p align="center">
  <b>FINAL FANTASY VII on iPhone and iPad, running natively.</b><br>
  Rebuilt for ARM64 and Metal from your own Steam copy — with touch controls, controllers, mods,
  and a dual-screen layout made for the iPhone Duo.
</p>

<p align="center">
  <a href="https://github.com/eepykith/ff7-recomp-ios/releases/latest"><img src="https://img.shields.io/github/v/release/eepykith/ff7-recomp-ios?include_prereleases&label=release&color=2ea44f" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue.svg" alt="GPL-3.0"></a>
  <a href="#requirements"><img src="https://img.shields.io/badge/iOS%20%2F%20iPadOS-17%2B%20·%20sideload-111111" alt="iOS and iPadOS 17 or later, sideload"></a>
  <a href="https://playported.com/ports/2882-final-fantasy-vii/"><img src="https://playported.com/badge.svg" alt="Listed on PlayPorted"></a>
</p>

<p align="center">
  <a href="#get-started"><img src="https://img.shields.io/badge/Quick%20start-Pick%20your%20route%20by%20certificate-2ea44f?style=for-the-badge" alt="Quick start: pick your route by certificate"></a>
  <a href="https://github.com/eepykith/ff7-recomp-ios/releases/latest"><img src="https://img.shields.io/github/v/release/eepykith/ff7-recomp-ios?style=for-the-badge&label=Download%20latest%20release&color=2ea44f" alt="Download the latest release"></a>
</p>

<p align="center">
  <a href="https://eepykith.github.io/ff7-recomp-ios/add.html?store=sidestore"><img src="https://img.shields.io/badge/Add%20to-SideStore-8b5cf6?style=for-the-badge" alt="Add to SideStore"></a>
  <a href="https://eepykith.github.io/ff7-recomp-ios/add.html?store=altstore"><img src="https://img.shields.io/badge/Add%20to-AltStore-018084?style=for-the-badge" alt="Add to AltStore"></a>
  <a href="#flarestore"><img src="https://img.shields.io/badge/FlareStore-Copy%20the%20repo%20link-111111?style=for-the-badge" alt="FlareStore: copy the repo link"></a>
</p>

<p align="center">
  <b>Already have Builder 0.12 or later?</b> It <a href="#updating">updates itself</a>: no need to download it here again.
</p>

<p align="center">
  <a href="#key-features">Key features</a> ·
  <a href="#whats-new-in-12">What's new</a> ·
  <a href="#get-started">Get started</a> ·
  <a href="#install-on-iphone-or-ipad">Install</a> ·
  <a href="docs/GUIDE.md">User guide</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#mods">Mods</a> ·
  <a href="#previous-releases">Previous releases</a> ·
  <a href="https://github.com/eepykith/ff7-recomp-ios/issues">Report a problem</a>
</p>

> [!IMPORTANT]
> **No game is included.** FF7Recomp makes the game from **your own copy of the 2026 Steam
> re-release** of FINAL FANTASY VII. From 1.0 it can do that **on your iPhone or iPad**: install
> FF7Recomp, sign in to Steam, and it downloads your game and builds it in about 6 minutes. Or use
> FF7Recomp Builder on a Mac or Windows PC, as before.

> [!NOTE]
> **[v1.2](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v1.2).** Played on an iPhone Duo
> through Midgar and out onto the world map; the full game is expected to be playable. Expect rough
> edges. Sideload only — not on the App Store.

---

## Key features

<table>
<tr>
<td width="50%" valign="top">

<p align="center"><img src="docs/screenshots/iphone18pro.png" alt="An iPhone 18 Pro held sideways, playing the start of the game: Cloud and Barret on the train platform with &quot;C'mon newcomer. Follow me.&quot; on screen; the 16:9 picture nearly edge to edge with screen glow in the narrow bars at the sides, L1 and Select top left, Start and R1 top right, the d-pad bottom left, the face buttons bottom right"></p>

**Native, not emulated**<br>
The PC game is rebuilt for ARM64 and drawn by FFNx on Metal, in 16:9 widescreen or the original
4:3, at a steady 60 FPS or an experimental 120. A soft screen glow can fill the bars.

</td>
<td width="50%" valign="top">

<p align="center"><img src="docs/media/1.0/battle-tray.gif" alt="Animation on an iPhone Duo held sideways: on Tifa's turn the battle tray lists her spells in the game's own columns, Blizzard and then Devil Ride B are tapped, and Tifa casts it"></p>

**Battles by touch**<br>
Full screen, a tray rises on each turn with the commands, spells and named targets to tap.
Enemy HP sits over the battle, and targets say when they're weak to your spell.

</td>
</tr>
</table>

<table>
<tr>
<td width="33%" valign="top">

<p align="center"><img src="docs/media/1.0/companion-battle.gif" alt="Animation on an iPhone Duo upright: the game on top, and below it the status panel on Tifa's turn; Magic opens her spells, a target is tapped, then E.Skill and Matra Magic" width="220"></p>

**Made for the iPhone Duo**<br>
The game above the fold, a live status panel or your guide below: in battle, tap commands,
spells and targets right on it. Closed, it fills the outer
screen. iPads held upright get the panel too.

</td>
<td width="33%" valign="top">

<p align="center"><img src="docs/media/0.10/map-tab-duo.png" alt="The Map tab on the world map on an iPhone Duo, with the party's marker" width="220"></p>

**A status panel with tabs**<br>
Battle commands, enemy details as Sense tells them, materia, items, key items, and a world map
with the party and vehicles on it.

</td>
<td width="33%" valign="top">

<p align="center"><img src="docs/media/panel-missables-list.png" alt="The gold Can be missed here: 3 strip opened on Shinra Bldg. 67F, listing what to pick up before leaving the Shinra Building" width="220"></p>

**Missable warnings**<br>
See what can still be picked up before you leave a place for good, without spoilers.

</td>
</tr>
</table>

<table>
<tr>
<td width="50%" valign="top">

<p align="center"><img src="docs/media/0.10/side-by-side.png" alt="Side by side on an iPhone 18 Pro (simulator): the game on the left, the status panel with its tabs and seven buttons on the right"></p>

**Side by side**<br>
Held sideways, the status panel can sit beside the game, on either side. Off, the game has
the whole screen.

</td>
<td width="50%" valign="top">

<p align="center"><img src="docs/media/0.10/crt-geom-closeup.png" alt="The game's picture through the crt-geom preset: a curved screen with rounded corners and scanlines"></p>

**RetroArch shaders and HDR**<br>
About 2,700 shader presets, from CRT-Royale to LCD grids, each with its own sliders. On HDR
screens, spells and Mako can shine brighter than white.

</td>
</tr>
</table>

<table>
<tr>
<td width="33%" valign="top">

<p align="center"><img src="docs/media/0.9/setups-list.png" alt="Ready-made Setups: Remastered Lite, Chibi and Original game, each with its mods, what is left to download and Use This Setup" width="150"></p>

**Mods built in**<br>
Browse 7th Heaven's catalogs, or pick a ready-made setup such as **Remastered** and let it
download. Profiles keep several mod lists.

</td>
<td width="33%" valign="top">

<p align="center"><img src="docs/media/0.8/steam-achievements-list.png" alt="Steam Achievements: 3 of 31 on Steam, each with its icon" width="220"></p>

**Steam and RetroAchievements**<br>
Unlock Steam achievements and FF7's RetroAchievements set as you play, and share saves with the
PC game through Steam Cloud. All opt-in.

</td>
<td width="33%" valign="top">

<p align="center"><img src="docs/media/0.10/extras-tab-duo.png" alt="The Extras tab on an iPhone Duo: the four switches, the counters and the date points, Aerith in the lead" width="220"></p>

**Boosters and extras**<br>
Faster or slower, no random battles, Battle+, EXP, AP and gil multipliers, save states, and who
you'll get on the Gold Saucer date.

</td>
</tr>
</table>

<table>
<tr>
<td width="60%" valign="top">

<p align="center"><img src="docs/media/1.1/tv-mode-tv.jpg" alt="On the TV: a battle on the grasslands, Cloud, Aerith and Tifa against a Kalm Fang"></p>

</td>
<td width="40%" valign="top">

<p align="center"><img src="docs/media/1.1/tv-mode-device.png" alt="On the device at the same time: the status panel on Cloud's turn with large command buttons, and the touch pad at its sides"></p>

</td>
</tr>
<tr>
<td colspan="2">

**Play on your TV**<br>
Screen Mirroring or a cable, and the game plays on the TV while your device becomes the status
panel and the touch pad. Connect or disconnect any time; the game keeps going.

</td>
</tr>
</table>

**Also:** a touch pad you can rearrange, or any Bluetooth controller with your own hotkeys · Enemy Skill
alerts · a guide reader with
GameFAQs, beside the game · Save anywhere · a Builder for Mac and Windows that updates itself.

<sub>Taken in 0.5.3 to 1.1, on an iPhone Duo and in the simulator.</sub>

---

## What's new in 1.2

**This release requires a game rebuild:** about 6 minutes in Game setup, no new download.

### Enemy Skill alerts and tracker

When a battle starts, a note says **Enemy Skill to learn** if an enemy has a skill your materia
doesn't know yet. A green sparkle and an **E.Skill** line mark that enemy on the status panel, and
**Extras › Enemy Skills** shows all 24 and where to learn them. [More →](docs/GUIDE.md#enemy-skills)

<p><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.2/enemy-skill-alert.gif" alt="Walking into the marsh, the Midgar Zolom attacks, and a note at the top says Enemy Skill to learn: Beta (Midgar Zolom)" width="640"></p>

### A cleaner way back in

After **Continue where you left off**, a screen says **Picking up where you left off**, with the
place and your play time, and clears once you're back.

<p><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.2/resume-cover.gif" alt="The Picking up where you left off screen, Shinra Bldg. 67F, 4:35 played, fading into the game where it was left" width="640"></p>

### More on the area map

Where floors lie on top of each other, the map draws yours as before and the others faint, marks
ladders with the way they go, and follows you when you climb. Hidden finds show as gold dots and
things to look at as pale ones. What you've taken leaves the map, and opened chests become outlines.
[More →](docs/GUIDE.md#area-map)

<p><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.2/area-map-levels.png" alt="On an iPhone Duo held upright: Mako Reactor 1, with your level of the map drawn bright, the floors below faint, a ladder marked with an arrow down, and an exit on another level marked ▼" width="320"></p>

### Controller hotkeys

Give a controller button to speed, slow motion, random battles, Battle+, save or load state, or the
side tray, in Settings › Controls › **Controller hotkeys**. [More →](docs/GUIDE.md#controller-hotkeys)

<p><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.2/controller-hotkeys.png" alt="The Controller hotkeys page in Settings: L3 for Speed up, Y for Random battles, R3 for Save state" width="320"></p>

### D-pad styles

The on-screen D-pad can be a ring (as before), a cross or four buttons. [More →](docs/GUIDE.md#d-pad-style)

<p><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.2/dpad-styles.png" alt="The three D-pad styles side by side: a ring, a cross and four buttons" width="560"></p>

### Also new

Achievement and Enemy Skill banners on the TV · **3× on or off** for the Speed button · **soundtrack mods now play** · fixes for gift-givers drawn as chests on the area
map, music after loading a battle save state, frozen battle gauges, New Threat 1.5 at
the Yuffie fight, Neo Bahamut's ground, enemies with more than 65,535 HP, and field and model
fixes from FFNx 1.26.

[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v1.2)

Earlier versions are under [Previous releases](#previous-releases).

---

## Screenshots

### Launcher and Steam

| Welcome | Home screen | Steam achievements |
| :---: | :---: | :---: |
| <img src="docs/screenshots/welcome.jpg" alt="Welcome: the FINAL FANTASY VII logo over Midgar, Your FINAL FANTASY VII is ready, five points, Play" width="260"> | <img src="docs/screenshots/home.jpg" alt="Home screen: the FINAL FANTASY VII logo over Midgar from the opening movie, with Play; Game files, Mods, Settings" width="260"> | <img src="docs/screenshots/steam-settings.jpg" alt="Settings, Steam achievements: Scan the Code from the Builder, Sign In with Another Phone" width="260"> |
| The first launch of a fresh install.<br><sub>Taken in 0.5.2</sub> | Art from your own opening movie, with **Play**.<br><sub>Taken in 0.5.2</sub> | Settings › Steam achievements: opt-in.<br><sub>Taken in 0.4</sub> |

![Achievement unlocked: First Blood, 5, over the top of the game](docs/screenshots/achievement-banner.jpg)
<p align="center"><sub>Taken in 0.4</sub></p>

<table>
<tr>
<td width="62%"><img src="docs/screenshots/duo-portrait.png" alt="An iPhone Duo open flat and upright in No. 5 Reactor: the 4:3 game, stretched to fill, across the top half; below the fold, the status panel with Cloud, Barret and Tifa, the quick buttons and the touch pad at the sides"></td>
<td>

### iPhone Duo, upright

Open or half-folded, the game sits in the **top half**, clear of the fold. Below it, a **status
panel** shows the location, play time, gil, HP / MP / Limit (and ATB and enemy HP in battle), with
quick buttons for the menu, save states, speed and battles.

A soft, blurred **reflection** of the game glows behind the panel and the pad; set its strength in
Settings › Display.

The pad sits at the sides and hides when a controller connects.

<sub>Taken in 0.5.3</sub>

</td>
</tr>
</table>

| iPhone Duo open, landscape | iPhone Duo closed (outer screen) |
| :---: | :---: |
| ![iPhone Duo open in landscape with screen glow: the 16:9 picture across the full width, the bars above and below filled with its blurred blue, the see-through pad over its edges](docs/screenshots/duo-open-landscape.jpg) | ![iPhone Duo closed: the 16:9 game on the outer screen with the pad clear of the camera](docs/screenshots/duo-closed.jpg) |
| **Widescreen** fills the width; **screen glow** fills the bars with the picture's colours.<br><sub>Taken in 0.3.4</sub> | The outer screen turns landscape; the pad stays clear of the camera.<br><sub>Taken in 0.3</sub> |

<p align="center">
  <img src="docs/media/duo-fold.gif" alt="3D animation of an iPhone Duo playing in 4:3 with Stretch to fill: closed and held sideways, the game on the outer screen; it unfolds upright, turns sideways open flat with the game filling the height, turns back upright and half-folds, the game above the fold and the status panel and pad below; then it closes back onto the outer screen" width="480">
</p>
<p align="center">From the outer screen to open flat to <b>half-folded</b>, the game follows the Duo. Shown in 4:3 with Stretch to fill.<br><sub>Taken in 0.5.3</sub></p>

<table>
<tr>
<td width="45%"><img src="docs/screenshots/ipad-portrait.png" alt="An iPad held upright, on the platform at the start of the game: the 16:9 game across the top of the screen; below, the status panel with location, play time and gil, Ex-SOLDIER's HP, MP and Limit, and the Menu, Save, Load, Speed, Battles and Battle+ buttons; L1 and Select, the d-pad on the left; Start and R1, X Switch, Y Menu, B OK and A Back on the right"></td>
<td>

### iPad, upright

The game starts at the **top of the screen**, and the status panel, its buttons and the pad use
all the space below it. The screen reflection glows behind the panel, as on the iPhone Duo.

<sub>Taken in 0.5.3</sub>

</td>
</tr>
</table>

| iPad, landscape (Stretch to fill, the iPad default) | iPad, landscape with the reflection |
| :---: | :---: |
| ![An iPad held sideways: the 16:9 picture stretched to fill the whole screen, L1 and Select top left, Start and R1 top right, the d-pad bottom left, the face buttons bottom right](docs/screenshots/ipad-landscape.png) | ![An iPad held sideways with Stretch to fill off: the 16:9 picture at the top, a soft reflection of it in the band below, where the d-pad and face buttons sit](docs/screenshots/ipad-landscape-reflection.png) |
| The whole screen, no bands; the pad over the corners.<br><sub>Taken in 0.5.3</sub> | Stretch to fill off: the picture keeps its shape, the reflection fills the band below.<br><sub>Taken in 0.5.3</sub> |

<p align="center">
  <img src="docs/media/ipad-rotate.gif" alt="Animation: an iPad playing in 4:3 is held sideways, the picture filling its height; it turns upright, and the game moves to the top while the status panel, its buttons and the pad appear below; then it turns back sideways" width="480">
</p>
<p align="center"><b>Turn it upright</b> and the status panel joins the game. Shown in 4:3, which fills most of an iPad's screen either way.<br><sub>Taken in 0.5.3</sub></p>

<table>
<tr>
<td width="40%"><img src="docs/screenshots/duo-guide.jpg" alt="iPhone Duo upright: the game on top, a text walkthrough open in the status panel's place, the pad at the sides"></td>
<td>

### A guide beside the game

📖 opens your guide where the status panel was, so you can read and scroll while you play.
**Find guides on GameFAQs** saves one for offline reading, or add your own TXT, HTML or PDF. Each
guide keeps your place. On a single screen it opens full screen and the game pauses.

<sub>Taken in 0.3</sub>

</td>
</tr>
</table>

| Your pad, your way | Buttons shown | Settings |
| :---: | :---: | :---: |
| ![Size and layout: the pad over a stand-in for the game, OK selected with a slider to resize it](docs/screenshots/pad-layout.jpg) | <img src="docs/screenshots/buttons-shown.jpg" alt="Buttons shown: D-pad, OK, Back, Menu, Switch, L1, R1, Select, Start, each with a switch" width="260"> | <img src="docs/screenshots/settings.jpg" alt="Settings: Appearance System/Light/Dark; Display: Picture 4:3, Frame rate 60 FPS, Stretch to fill, Advanced lighting, Off in battles, Screen glow, Screen reflection, Reflection strength 150%" width="260"> |
| **Size and layout**: drag to move, tap one to resize; kept for each way you hold the device.<br><sub>Taken in 0.3</sub> | Hide any button; it still works on a controller.<br><sub>Taken in 0.3</sub> | Widescreen or 4:3, stretch to fill, frame rate, advanced lighting, glow, reflection, light or dark launcher.<br><sub>Taken in 0.5.2</sub> |

| Mods | Get Mods | A catalog mod |
| :---: | :---: | :---: |
| <img src="docs/screenshots/mods.jpg" alt="Mods: Get Mods, 11 overlaps between mods, Storage (mods use 34 GB, 124 GB free, a bar of the biggest mods), then the mods in load order with their sizes and on/off switches" width="260"> | <img src="docs/screenshots/getmods.jpg" alt="Get Mods: 7th Heaven's catalogs, 115 mods, All / Installed / Updates" width="260"> | <img src="docs/screenshots/moddetail.jpg" alt="Echo-S in Get Mods: preview, category, author, version, size, Install" width="260"> |
| How much room each mod takes; numbered load order, the first wins. Drag to reorder; switch each on or off.<br><sub>Taken in 0.5.2</sub> | 7th Heaven's Qhimm and Sega catalogs: search, categories, updates.<br><sub>Taken in 0.2.3</sub> | Preview and details; **Install** downloads it in the background.<br><sub>Taken in 0.2.3</sub> |

| Touch and hold a mod | Mod options |
| :---: | :---: |
| <img src="docs/screenshots/modmenu.jpg" alt="Touch and hold a mod: Options and Delete" width="260"> | <img src="docs/screenshots/modoptions.jpg" alt="Compact Battle UI options: switched on, Battle UI Style" width="260"> |
| **Options…** or **Delete**.<br><sub>Taken in 0.2.3</sub> | The mod's own settings, applied the next time the game starts.<br><sub>Taken in 0.2.3</sub> |

| First launch | FF7Recomp Builder (Mac) | Download from Steam |
| :---: | :---: | :---: |
| <img src="docs/screenshots/setup.jpg" alt="First launch: game files confirmed, Play" width="260"> | ![FF7Recomp Builder: your game found and checked, Build FF7Recomp.ipa](docs/screenshots/mac-builder.jpg) | ![Download from Steam: sign in once with a QR code; downloaded game files kept for the next build, with Remove](docs/screenshots/mac-steam.jpg) |
| Confirms your Steam game files, then **Play**. Mods unlock after that.<br><sub>Taken in 0.2.3</sub> | Finds Steam or your download, checks your copy, builds **FF7Recomp.ipa**.<br><sub>Taken in Builder 0.3.5</sub> | Sign in once with a QR code in the Steam app; the files come straight from Steam.<br><sub>Taken in Builder 0.3</sub> |

---

## Requirements

| You need | Details |
| --- | --- |
| **An iPhone or iPad that builds it, or a computer** | **On the device:** about **5 GB free** and your **development** signing certificate (`.p12`; a distribution one doesn't work); see [On your iPhone or iPad](#on-your-iphone-or-ipad). **Or a computer.** **Mac:** Apple silicon or Intel, macOS 14 or later, about **8 GB free** (game download, build and IPA). **No Xcode**: the Builder carries its own compiler. **Windows:** Windows 10 or 11, 64-bit, about **5 GB free** besides the game; nothing else to install. |
| **FINAL FANTASY VII on Steam** | The **2026 re-release**, as Steam sells it today. The 2013 Steam version, patched or modded installs are not supported. |
| **An iPhone or iPad** | iOS / iPadOS 17 or later. Played and tested on the iPhone Duo; see [Known gaps](#known-gaps). |
| **A way to sideload** | [FlareStore](#flarestore), [SideStore](https://sidestore.io/), [AltStore](https://altstore.io/), [Sideloadly](https://sideloadly.io/), a development profile, or similar. To build on the device, one that signs with a **development** certificate you can export as a `.p12`. With a distribution certificate, build with a computer. |

---

## Get started

How you install depends on the certificate your signing tool uses. There are two kinds, and iOS
treats a game built on the device differently with each.

| Your certificate | Your route |
| --- | --- |
| **Development** | [Build on your iPhone or iPad](#on-your-iphone-or-ipad): no computer needed. A computer works too |
| **Distribution** | [Build with a computer](#with-a-computer). iOS won't start a game built on the device |

**Not sure which you have?** **FlareStore tells you your certificate's type.** With other tools, ask
where you got it, or open the `.mobileprovision` file that came with it as text and find `get-task-allow`: `true` means development; `false`, or no such line, means
distribution. FF7Recomp also says at the top of Game setup when it's signed with a distribution one.
[More in the user guide →](docs/GUIDE.md#development-or-distribution-certificate)

| | On your iPhone or iPad | With a computer |
| --- | --- | --- |
| **Certificate** | Development only | Development or distribution |
| **You install** | `FF7Recomp-1.2.ipa` from Releases | FF7Recomp Builder, then the IPA it builds |
| **It builds** | On the device, in about 6 minutes | On the Mac or PC, in a few minutes |
| **Updates** | From your app store's repo; sometimes it builds again | Builder › Update and Restart, build, install |
| **You need** | Your signing certificate (`.p12`) and its password | A Mac or a Windows PC |

<a id="on-your-iphone-or-ipad"></a>

### Development certificate: build on your iPhone or iPad

1. **Install FF7Recomp.** Download `FF7Recomp-1.2.ipa` from
   [Releases](https://github.com/eepykith/ff7-recomp-ios/releases/latest) and install it with your
   signing tool ([see Install](#install-on-iphone-or-ipad)). Or add FF7Recomp's repo to your app
   store and install it from there: `https://github.com/eepykith/ff7-recomp-ios/releases/latest/download/FF7Recomp-source.json`
2. **Download your game.** Open FF7Recomp: Game setup › **Download from Steam**, and sign in to Steam
   with your user name, password and Steam Guard. It takes the game files only (about 3.3 GB).
3. **Add your signing certificate:** **Add Signing Certificate…**, then the `.p12` your app store
   signs with and its password. FF7Recomp needs it to sign the game it builds, so iOS lets it run.
   It stays in your device's Keychain.
4. **Build:** **Build the Game on This iPhone**, and keep FF7Recomp on screen until it says
   **Built** (about 6 minutes on an iPhone Duo).
5. **Close FF7Recomp, open it again**, tap **Continue**, then **Play**.

The [user guide](docs/GUIDE.md#build-the-game-on-your-device) has every step, and what to do if a
build stops.

> [!NOTE]
> **Have FF7Recomp from the Builder already?** Keep updating it with the Builder, or install
> `FF7Recomp-1.2.ipa` over it: your saves, mods and settings stay, and it downloads your game files
> and builds the game again.

<a id="with-a-computer"></a>

### Distribution certificate, or you'd rather use a computer

The Builder on a Mac or Windows PC makes an IPA with the game code compiled in, but leaves the
large game data folder out. Import your separate Steam game folder in FF7Recomp after installing.
Sign that IPA with your certificate, as you would any app. An IPA from the Builder hasn't been
confirmed yet with a distribution certificate:
[tell us how it goes](https://github.com/eepykith/ff7-recomp-ios/issues).

#### 1. Download the Builder

From [Releases](https://github.com/eepykith/ff7-recomp-ios/releases/latest):

- **Mac:** `FF7Recomp-Builder-Mac-<version>.zip` (about 140 MB). Unzip it and move **FF7Recomp
  Builder** to Applications.
- **Windows:** `FF7Recomp-Builder-Windows-<version>.zip` (about 145 MB). Unzip it anywhere and
  open **FF7Recomp Builder.exe**.

<a id="updating"></a>

> [!NOTE]
> **You only download the Builder once.** All Builder versions from **0.12** on, for Mac and Windows,
> update themselves: when a new release is out, open the Builder and choose **Update and Restart**.
> Then build a new IPA and install it over the old one; your saves and mods stay. With a Builder
> older than 0.12, download the new one from Releases this one time.

> [!TIP]
> The Builder is **not notarized or signed** yet. **Mac:** the first time, right-click it →
> **Open**, or go to System Settings → Privacy & Security → **Open Anyway**. **Windows:** if
> SmartScreen says "Windows protected your PC", choose **More info** → **Run anyway**.

#### 2. Get your game files

- **Download from Steam…** — sign in once by scanning a QR code with the Steam app on your phone
  (Steam Guard › Scan a QR code). You never type your Steam password into the Builder. It downloads
  the files your account owns (about 3.6 GB) straight from Steam and checks each one; no Mac Steam
  app needed. If the download stops, press it again and it picks up where it left off.
- **Or use your Steam install** — the Builder finds it, or **Choose…** its folder.
- **On Windows**, install FINAL FANTASY VII with Steam; the Builder finds it in your Steam
  libraries, or you choose its folder. If you use 7th Heaven or other mods, verify the game's files
  in Steam first.

The Builder checks that your copy is the game as Steam sells it today, with no patches.

> [!TIP]
> **"FF7Recomp Builder wants to access key … Steam sign-in … in your keychain"** is the Builder
> asking for the Steam sign-in it saved in your Mac's Keychain, so you don't scan the QR code
> again. It holds a sign-in token, never your Steam password. Type your **Mac's login password** and choose
> **Always Allow**. A new version of the Builder asks once more, because macOS sees it as a
> different app. Up to 0.12.1 it asks as it opens, and no window shows until you answer; later
> versions ask only when you download from Steam or get the code for your device. **Deny** only
> means you sign in to Steam again. (On Mac only: the Windows Builder keeps its Steam sign-in for your Windows user, for the achievements code.)

#### 3. Build your IPA

Click **Build FF7Recomp.ipa…**. The Builder translates the game to C, compiles it for iOS/iPadOS
with its own compiler, and packs the app and compiled game code without the large `data/` folder.
On Windows you pick where to save it. The first build takes a few minutes; the IPA is smaller, and
you import the game data separately from Files on the device.

#### 4. Install and play

[Sideload the IPA](#install-on-iphone-or-ipad), open **FF7Recomp**, choose **Find my FF7 folder…**
and import your separate Steam install when prompted. The app copies the required files into its
writable Application Support folder, checks them, then lets you tap **Play**.

> [!CAUTION]
> The IPA contains the compiled game code built from **your** copy, but not the original game data.
> Keep your game data separate and do not redistribute it. The Builder itself contains no game code
> and no game files.

Building the project itself from source (contributors): see [`docs/BUILDING.md`](docs/BUILDING.md).

---

## Install on iPhone or iPad

FF7Recomp is **sideload only** — it isn't on the App Store. You install `FF7Recomp-1.2.ipa` from
Releases (it builds the game on the device), or the **IPA you built** with the Builder, with any
signing tool you already trust; these are the usual ones.

> [!WARNING]
> When your tool **re-signs** the IPA, keep the
> **`com.apple.developer.kernel.extended-virtual-addressing`** entitlement. The game reserves a
> 4 GB address window, and dropping it often stops the game from starting. If the tool offers an
> entitlements list or a "keep entitlements" option, leave it on.

> [!TIP]
> **No FF7Recomp folder in Files › On My iPhone?** Some signing tools drop the app's Files sharing
> when they re-sign. Re-sign with **file sharing / document browser** support turned on (the name
> varies) and install over the top; your saves, mods and guides stay.

<a id="flarestore"></a>

<details>
<summary><b>FlareStore</b></summary>

**What is FlareStore?** [FlareStore](https://flarestore.app/) is a set of iOS signing and sideloading
tools: a certificate store, a Web Signer that signs IPAs in your browser, and the FlareStore app, which
installs apps from repos. You don't need a Mac or Xcode, and it works on iPhone and iPad. You register
your device's UDID once, get a signing certificate, and install signed apps straight to the device.

New to FlareStore? Sign up with [this referral link](https://flarestore.vip/r/eepykith) to support
FF7Recomp's developer.

1. In FlareStore, add FF7Recomp's repo (in FF7Recomp: Settings › Get Updates in Your App Store ›
   **Copy Repo Link for FlareStore**):
   `https://github.com/eepykith/ff7-recomp-ios/releases/latest/download/FF7Recomp-source.json`
   Or import `FF7Recomp-1.2.ipa` (or the IPA you built) from Files.
2. Install FF7Recomp from the repo. Later versions show there too; install them over the one you
   have.
3. To build on the device, it has to be a **development** certificate: iOS won't start a game built
   there with a distribution one. FlareStore tells you which type yours is
   ([more](docs/GUIDE.md#development-or-distribution-certificate)).
   With a distribution certificate, [build with a computer](#with-a-computer) and install that IPA.
4. To build on the device, FF7Recomp needs the `.p12` certificate you signed in FlareStore with, and
   its password: put the file in Files and add it in Game setup.

</details>

<details>
<summary><b>SideStore</b></summary>

1. Install [SideStore](https://sidestore.io/) on your device (follow their current pairing and
   refresh setup).
2. Copy `FF7Recomp.ipa` to the device (Files, AirDrop, a cloud folder…), or for the app that
   builds on the device, add FF7Recomp's repo in SideStore (in FF7Recomp: Settings › Get Updates in Your
   App Store › **Add to SideStore**).
3. In SideStore → **My Apps**, install from that IPA, or install FF7Recomp from the repo.
4. If SideStore shows entitlements, check that extended virtual addressing stayed on.
5. Keep SideStore's signing refreshed as their docs describe (free Apple IDs expire after a short
   time).

</details>

<details>
<summary><b>AltStore</b></summary>

1. Run [AltServer](https://altstore.io/) on your computer and install **AltStore** on the device.
2. Put `FF7Recomp.ipa` in Files on the device (or open it from AltStore's import).
3. Install the IPA in AltStore. For the app that builds on the device, you can add FF7Recomp's repo
   instead (in FF7Recomp: Settings › Get Updates in Your App Store › **Add to AltStore**), and
   install it and its updates from there. AltStore PAL, in the EU, can't add it.
4. Keep extended virtual addressing when AltStore re-signs; refresh through AltServer as needed.

</details>

<details>
<summary><b>Sideloadly</b></summary>

1. On a Mac or Windows PC, open [Sideloadly](https://sideloadly.io/), connect the device, and sign
   in with your Apple ID when asked.
2. Drop in `FF7Recomp.ipa`.
3. In the advanced options, **keep** extended virtual addressing — don't use a mode that strips
   custom entitlements.
4. Install, then trust the developer in Settings → General → VPN & Device Management if iOS asks.

</details>

<details>
<summary><b>Other tools</b></summary>

| Tool | How |
| --- | --- |
| **Xcode** (free or paid Apple Developer account) | Sign with a development profile you control and install to a paired device. Same entitlement rule. |
| **Other re-signing tools** | Sign the IPA for your Apple ID or team and install over USB or Wi-Fi. Prefer tools that keep the app's entitlements. |

</details>

With a free Apple ID, apps signed by SideStore, AltStore or Sideloadly need a **refresh** or
reinstall every few days; a paid developer account lasts longer. Labels change between versions —
when in doubt, check the tool's own docs and the entitlement warning above.

---

## User guide

**[Read the user guide →](docs/GUIDE.md)** Every feature, what it does and where to find it:
[controls](docs/GUIDE.md#controls), the [status panel](docs/GUIDE.md#status-panel),
[battles by touch](docs/GUIDE.md#battles-by-touch), [saving](docs/GUIDE.md#saving),
[boosters](docs/GUIDE.md#game-boosters), [screen effects](docs/GUIDE.md#picture-and-screen-effects),
[mods](docs/GUIDE.md#mods), [achievements](docs/GUIDE.md#achievements) and
[fixing problems](docs/GUIDE.md#help-and-problem-reports).

It has a table of contents, an [A-Z index](docs/GUIDE.md#a-z-index) and a list of
[every setting](docs/GUIDE.md#every-setting). It's in the app too, with a search and without
internet: **Settings › User guide**.

---

## Playing

### Controls

| Input | How it works |
| --- | --- |
| **Touch pad** | See-through buttons: a round 8-way d-pad, big **OK** (A) and **Back** (B), with **Menu** (Y) and **Switch** (X) above. Slide across them without lifting; multi-touch. Choose which buttons show (Settings › Controls › Buttons shown) and move or resize them (Size and layout, kept for each way you hold the device). |
| **Controller** | Any Bluetooth game controller. The pad hides when one connects (Settings › Controls: hide with a controller, always or never). |
| **Save states** | The status panel's Save / Load, or Select + L1 / Select + R1. |
| **Guide** | 📖 beside ✕: save GameFAQs guides for offline reading, or add your own TXT / HTML / PDF. Beside the game on the Duo upright; full screen elsewhere, with the game paused. |
| **Quit** | ✕ → Quit closes the app (one game session per launch); open FF7Recomp again to play. |

### iPhone Duo

| How you hold it | Layout |
| --- | --- |
| Open or half-folded, upright | The game in the top half; status panel (or guide) and pad below, with a reflection glowing behind them |
| Open in landscape, or closed | The game fills the active screen (Side by side off, the default) |
| In landscape, Side by side on | The game on one side, the status panel and its buttons on the other |

Side by side (Settings › Status panel) is off by default, so landscape stays a full-screen game and
the status panel shows only when you hold the device upright. Turn it on to keep the panel in
landscape too.

### Your files

In the **Files** app → **On My iPhone** (or iPad) **› FF7Recomp**:

| Folder | What's in it |
| --- | --- |
| `Saves` | Game saves (`save00.ff7` …) |
| `Save States` | Save states |
| `Mods` | 7th Heaven mods (`.iro` or folders) and their load order (`profile.xml`) |
| `Guides` | Your own guides (TXT, HTML, PDF) for the 📖 reader |
| `Logs` | Logs to attach when reporting a problem |

Use them to back up, move between devices, or add files by hand.

---

## Mods

Browse **Get Mods** in the app, or drop archives into the `Mods` folder. The Mods list sets the
load order; the first mod wins.

**Ready-made Setups** (Mods page) are tested mod lists from FF7Recomp for Android: pick one and it
becomes a profile, downloading what's missing. **Profiles** keep several mod lists to switch
between; they share your saves and the mods themselves (FF7Recomp › Mods › Profiles in Files).

### Tested together (iPhone Duo, 0.2.x)

Eight mods on at once (about 63,000 replaced files), with save states, in a short playthrough:

| Mod | Category | Status | Notes |
| --- | --- | :---: | --- |
| [Tsunamods] Echo-S 7 | Gameplay | ✅ | 3.2 GB; its code patches apply |
| [Tsunamods] Enhanced Stock UI | UI | ✅ | |
| [Tsunamods] Cosmo Memory | Media | ✅ | |
| [Tsunamods] SYW Unified Field Textures | Field | ✅ | Black backgrounds after loading a save state fixed in 0.2.3 |
| [Tsunamods] SYW Unified Battle Textures | Battle | ✅ | |
| [Tsunamods] SYW Unified Spell Textures | Spell | ✅ | |
| NinoStyle HD Field Models | Field models | ✅ | |
| NinoStyle Battle Models | Battle models | ✅ | |
| Jessie Mod | Misc | ✅ | Simulator only; Options… works |

✅ works · ⚠️ works with issues · ❌ doesn't work

Tried another mod? [Tell us how it went](https://github.com/eepykith/ff7-recomp-ios/issues).

> [!NOTE]
> With this set, `FFNx.log` may mention a missing field piece (`AUGC1.RSD`); nothing looks wrong on
> screen so far. **Not in the app yet:** downloads from Mega or forum pages (use Safari, then
> **Import Mods**) and **RAR** archives.

---

## Status

### Known gaps

| Area | Status |
| --- | --- |
| Controller hotkeys (1.2) | Not tried with a physical controller yet |
| Distribution certificates (1.2) | Can't build on the device; use the Mac or Windows Builder. An IPA from the Builder hasn't been confirmed with one yet |
| TV mode (1.1) | Tried on an iPhone Duo only |
| Pick up where you left off (1.1) | Tried on an iPhone Duo only |
| Building on the device (1.0) | Built and played on an iPhone Duo only; iPads, and iPhones with less memory, not tried yet (they build fewer files at once, so it takes longer). Once, a build stopped compiling until FF7Recomp was opened again; it then went on where it was |
| A new signing certificate (1.0) | Not tried yet: if your app store signs FF7Recomp with a different certificate, the game you built may not load. FF7Recomp then asks you to build again |
| Repo in app stores (1.0) | Works in FlareStore from the address on GitHub; not tried yet in SideStore or AltStore |
| Other iPhones and iPads | Played on a real iPhone Duo only; tested in the simulator on iPhone 17, iPhone 18 Pro and Pro Max, iPad (A16) and iPad mini |
| Narrow fields in 16:9 | Fields whose backgrounds aren't wide enough keep 4:3 with side bars; a widescreen field mod such as Cosmos Limit Break (Get Mods) fills them |
| Save states from before 0.5 | Don't load in 0.5 (the engine says so); game saves are not affected |
| Intel Macs | The Builder's compiler and Python are built for Intel, but not yet tried on an Intel Mac |
| Notarization | The Builder isn't notarized: right-click → Open the first time |
| Windows Builder signing | Not signed: SmartScreen asks the first time (More info → Run anyway). x64 build; not yet tried on Windows on ARM |
| Mod downloads | Mega and forum pages need Safari and Import Mods; RAR isn't supported |
| 4:3 movies in widescreen | Some keep their own black sides, which the screen glow can't fill |
| 120 FPS | Steady for 10 minutes on the iPhone Duo with glow or reflection on; longer sessions and other devices not yet measured |
| Original frame rate | Runs at about 29.7 FPS instead of 30 since it rests between frames |
| Quitting | Closes the app; open it again to play |

---

## Previous releases

Tap a version to see what it brought.

<details>
<summary><b>1.1</b>: Play on your TV, pick up where you left off, a map of where you are, report a problem in two taps; 1.1.1 fixes a black TV and missing battle music</summary>

**1.1.1** fixes a TV that could stay black in TV mode, and missing battle music after picking up where you left off ([notes](docs/releases/v1.1.1.md)).

**Play on your TV.**

Connect a TV with **Screen Mirroring** (Control Center) or a cable, and the game plays on the TV
while your device shows the status panel full screen, with the touch pad at its sides. Connect or
disconnect any time: the game moves over and keeps going. TV mode has its own button layout in
Settings › Size and layout › **With a TV**.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.1/tv-mode-tv.jpg" alt="On the TV: a battle on the grasslands, Cloud, Aerith and Tifa against a Kalm Fang, with the Attack, Magic, Item window" width="440"> <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.1/tv-mode-device.png" alt="On the device at the same time: the status panel on Cloud's turn, with large Attack, Magic, E.Skill and Item buttons and the touch pad at its sides" width="300"></p>

**Pick up where you left off.**

If iOS closes FF7Recomp while it's in the background, **Play** asks **Continue where you left
off?** and takes you straight back, with no progress lost since your last save point. Turn it off in
Settings › **Pick up where you left off**.

<p><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.1/resume-prompt.png" alt="After tapping Play: Continue where you left off? Mythril Mine, 6:27 played, with Continue, Start Normally and Cancel" width="420"></p>

**A map of where you are.**

In towns and dungeons the **Auto** and **Map** tabs show the place's own map, with you on it:
exits and where they lead, items, materia and gil to pick up, and save points. On the world map the
panel follows the party up close; tap it for the whole world.

<p><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.1/area-map.png" alt="On an iPhone Duo held upright: the Mythril Mine with its own map on the status panel, exits named with where they lead and you marked in red" width="320"> <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.1/world-close-up.gif" alt="The world map close-up on the status panel; a tap shows the whole world, and another goes back to the close-up" width="320"></p>

**Report a problem in two taps.**

**Settings › Help › Report a Problem**, or ✕ during the game. Sign in to GitHub once, in a card
over the game; after that, a few words and **Send Report** post it with the version, settings, mods
and logs, with no user names in them.

<p><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.1/report-problem.png" alt="The Report a Problem sheet: a box for what happened, Include logs switched on, and What's sent" width="560"></p>

**Also new.**

The battle tray stays up all battle · **Sharpen** in Settings › Display · save states that still
load after an update · Game Mode while you play · RetroAchievements unlocks wait out an expired
sign-in or a busy server.

[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v1.1)

</details>

<details>
<summary><b>1.0</b>: Build the game on your iPhone or iPad, updates from your app store, Steam sign-in with your password, long lists in the battle tray</summary>

**Build the game on your iPhone or iPad.** No computer needed any more. Install `FF7Recomp-1.0.ipa` from Releases, and FF7Recomp downloads
your game from Steam and builds it on the device, the way the Builder does on a Mac or PC: about 6
minutes on an iPhone Duo. It signs the game with your own certificate, so iOS lets it run. Your game
files and the game you built stay when you update. [How it works →](#on-your-iphone-or-ipad)

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.0/download.png" alt="Game setup on an iPhone Duo: Downloading from Steam, 1.23 of 3.49 GB: 35 %" width="260"> <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.0/building.png" alt="Building on an iPhone Duo: Compiling the game, 36 of 69, with the files compiled so far and the memory free" width="260"> <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/1.0/built.png" alt="Built: two steps before you can play, Close FF7Recomp and open it again, with a blue Close FF7Recomp button (iPhone Duo)" width="260"></p>

**Updates from your app store.** Add FF7Recomp's repo to FlareStore, SideStore or another store that reads AltStore repos, and new
versions show there. FF7Recomp's main page says **Update Available** too. When an update changes the
game's engine, FF7Recomp asks you to build the game again; no new download.

**Sign in to Steam with your password.** Steam sign-in, for downloading and for achievements, now takes your user name and password, then
Steam Guard: approve it in the Steam app, on the same device too, or type the code. Scanning a code
from the Builder still works.

**Fixed: long lists in the battle tray.** Long Magic, Summon, E.Skill, Item and Limit lists stay inside their window, and spells keep the
places they have in the game's own menu.

[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v1.0)

</details>

<details>
<summary><b>0.12.1</b>: The user guide in the app, easier targets in the battle tray, Limits straight to their target, the side tray on either side, HDR highlights</summary>

**The user guide, in the app.** **Settings › User guide** has every feature, what it does and where to find it, with a table of
contents and a search, and works without internet. The same guide is [on GitHub](docs/GUIDE.md).

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.12.1/guide-contents.png" alt="Settings, User guide: a search field and the contents, from First start to Mods (simulator)" width="240"> <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.12.1/guide-search.png" alt="Searching the guide for battle tray: 14 results with the words in bold (simulator)" width="240"></p>

**Easier targets in the battle tray.** The tray lists one side at a time, so enemy names fit in full; **Party** and **Enemies** change
sides. **OK** is large and green, and the tray uses more of the screen's width.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.12.1/tray-targets.png" alt="Aiming Cloud's Limit in the battle tray: Custom Sweeper A and B with full names and HP, a large green OK, Sweeper A in gold at the top left (simulator)" width="520"></p>

**Limits go straight to their target.** Tapping an enemy for a Limit such as Braver or Cross-slash used to step the cursor around until it
got there. It now goes straight there, like every other attack, and only the enemy you aim at
lights up.

**The side tray, on either side.** The side drawer is now the **side tray**, and it can open from the right: Settings › Single Screen
Mode › Side tray › **On the right side**.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.12.1/side-tray-right.png" alt="The side tray open on the right of the world map, with the map, the party's marker and the seven buttons (simulator)" width="520"></p>

**HDR highlights.** HDR now comes on as the game starts, and large bright areas no longer turn into a wall of white.
[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.12.1)

</details>

<details>
<summary><b>0.12</b>: Updates for the Builder and the app, what can be missed in the side drawer, Limit bars in the battle tray</summary>

**The Builder updates itself.** When a newer release is out, the Mac and Windows Builders say
**Builder Update Available** when they open; **Update and Restart** downloads the new one, puts it
in place and opens it again. Your game, Steam download and builds stay. 0.12 should be the last Builder
to download by hand.

**The app tells you when there's an update.** When a new version is out, FF7Recomp's main page shows
**Builder Update Available** under Settings; a tap opens the release.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.12/builder-update-row.png" alt="The main page with Builder Update Available - v0.12 under Settings (simulator, a newer release made up for the picture)" width="520"></p>

**What can be missed, in the side drawer.** In Single Screen Mode the drawer has Auto and Extras
tabs outside battles: Auto lists what can be missed in this part of the story, and the drawer's
handle glows light yellow while something can be.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.12/drawer-auto.png" alt="The side drawer on the Shinra Building's 70th floor: Auto and Extras tabs, Can be missed here: 3, and the list (simulator)" width="420"> <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.12/handle-glow.png" alt="The drawer's handle glowing light yellow on the left edge (simulator)" width="200"></p>

**A Limit bar in the battle tray** under each party member's name, and **the guide and quit
buttons stay up** while the tray is. [Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.12)

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.12/tray-limit.png" alt="The battle tray's party cards, each with a pink Limit bar under the name (simulator)" width="420"></p>

</details>

<details>
<summary><b>0.11.1</b>: Enemy HP for the whole battle, the ATB as a gold outline, a handle for the side drawer</summary>

**Enemy HP for the whole battle.** Settings › Single Screen Mode › Enemy HP › Always show keeps
the enemy HP in the top-left corner up from the start of the battle to the end: between turns,
with the tray put away, with a controller, or with the battle tray off. Off by default.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.11.1/enemy-hp-always.png" alt="Two Custom Sweepers with their HP bars at the top left while the game's own battle menu is up and the battle tray is put away (simulator)" width="520"></p>

**The ATB as a gold outline.** Each party card, in the battle tray and on the panel, draws its
ATB gauge around its edge: the gold line runs round as it fills and closes when they're ready.
Red still means a command is waiting, green whose turn it is.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.11.1/atb-outline.gif" alt="Cloud's card turns from red to a gold line running round its edge until it closes and Switch lights up (simulator)" width="480"></p>

**A handle for the side drawer.** A small handle on the left edge shows where the drawer is; tap
or pull it to open the drawer, and the open drawer has one to close it.

**HP and MP in full in the turn header.** The panel's battle header puts the name over the Limit
bar, with HP over MP in full beside them, as the battle tray has them.
[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.11.1)

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.11.1/turn-header.png" alt="The panel's turn header: Cloud's portrait, Ex-SOLDIER's turn over the Limit bar, HP 291/302 over MP 54/56 (simulator)" width="480"></p>

</details>

<details>
<summary><b>0.11</b>: Single Screen Mode: the battle tray, enemy HP over the battle, the side drawer; portraits</summary>

**Single Screen Mode.** Hold the device sideways with Side by side off and the game fills the
whole screen. Battles can now be played by touch there too, without the status panel. Its
settings have their own section: Settings › Single Screen Mode.

**The battle tray.** On each turn the battle menu rises from the bottom: the party with their HP,
Back and Switch, and the commands, spells and targets to tap, with enemies listed by name ("Kalm
Fang A", "Kalm Fang B") and weakness badges on them. It drops once the action is chosen, the
on-screen pad steps aside while it's up, and it never covers the fighters. Not shown with a
controller.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.11/battle-tray.gif" alt="Animation on an iPhone Duo held sideways: the battle tray rises on Aerith's turn, Magic and Fire are tapped, and both Kalm Fangs show Weak ×2" width="520"></p>

**Enemy HP over the battle.** While the tray is up, each enemy's name and HP bar sit over the
battle in the top-left corner, as on FF7Recomp for Android; the one you're aiming at turns gold.
Settings › Single Screen Mode › Enemy HP turns it off.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.11/enemy-hp.png" alt="Kalm Fang A, Kalm Fang B and Prowler with HP bars at the top left of the battle, Kalm Fang A in gold, the battle tray below (iPhone Duo)" width="520"></p>

**The side drawer.** Swipe in from the left edge: in battle it shows each enemy's weaknesses and
what can be stolen, dropped or morphed; outside battle, the Extras tab. The panel's seven buttons
sit at its bottom. Swipe it back or tap the game to close it.

<p align="center">
  <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.11/side-drawer-enemies.png" alt="The side drawer in battle on an iPhone Duo: Kalm Fang weak to Fire, Ether to steal, Potion dropped, Hi-Potion from Morph; Prowler below" width="420">
  <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.11/side-drawer-extras.png" alt="The side drawer on the world map on an iPhone Duo: the Extras tab with the four switches, the counters and the date points" width="420">
</p>

**Portraits and whose turn it is.** The panel's battle header reads like Android's: "Cloud's
turn" with the portrait, HP, MP and Limit bar, and the rest of the party beside it with portraits,
ATB bars and **NEXT** on who's up after. The faces come from your own game files.
[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.11)

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.11/turn-strip.png" alt="Side by side in the simulator, first battle: Ex-SOLDIER's turn with Cloud's portrait, HP, MP and Limit bar above his commands" width="640"></p>

</details>

<details>
<summary><b>0.10</b>: Side by side, RetroArch shaders, Map and Extras tabs, weakness badges</summary>

**Side by side.** Hold the device sideways and the status panel sits beside the game, with its
buttons under it (Settings › Status panel › Side by side; Swap sides puts it on the left). It's
off by default: leave it off and the game fills the screen in landscape, with the status panel
only when you hold the device upright.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/side-by-side.png" alt="Side by side on an iPhone 18 Pro (simulator): the game with the crt-geom shader on the left, the status panel with its tabs and seven buttons on the right" width="640"></p>

**RetroArch shaders.** Settings › Display › RetroArch shader downloads libretro's slang shader pack
(about 2,700 presets) and puts any of them on the game's picture: CRT-Royale, crt-geom, scanlines,
LCD grids, smoothing and more. Search the list by name, and tune the preset with a slider for each
of its settings. A preset applies the next time the game starts; heavy ones cost frame rate and
battery. As on FF7Recomp for Android 2.0.18.

<p align="center">
  <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/crt-geom-closeup.png" alt="The game's picture through the crt-geom preset: a curved screen with rounded corners and scanlines" width="440">
</p>
<p align="center">
  <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/shader-page.png" alt="Settings, RetroArch shader: the shader pack with 2,668 presets, the crt-geom preset and Turn off" width="290">
  <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/shader-search.png" alt="The preset list searched for royale, showing CRT-Royale variants" width="290">
  <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/shader-sliders.png" alt="Sliders for crt-geom's settings, such as curvature radius and corner size" width="290">
</p>

**Map tab.** The world map, read from your game files, with a pulsing marker where the party is
and where each vehicle was left (Highwind, buggy, Tiny Bronco, chocobo, submarine). Auto switches
to it on the world map; before you get there it shows the party's last visit.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/map-tab-duo.png" alt="The Map tab on the world map on an iPhone Duo, with the party's marker" width="300"></p>

**Extras tab.** Big switches for Speed, Slow, No battles and Battle+; a banner while a countdown
runs; the save's counters (battles fought, escapes, enemies defeated, chocobo races won, key
items); and the date points for Aerith, Tifa, Yuffie and Barret, with a heart on who you'll get
on the Gold Saucer date.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/extras-tab-duo.png" alt="The Extras tab on an iPhone Duo: the four switches, the counters and the date points, Aerith in the lead" width="300"></p>

**The panel's buttons, as on Android.** One row of seven with icons under the panel: Menu, Save,
Load, Speed, Slow, No battles and Battle+. A booster that's on is outlined in gold. **Slow** (half
or quarter speed) is new, and No battles and Battle+ no longer hide in a menu.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/panel-tour.gif" alt="Animation: the status panel goes from Auto to Map, then Extras; No battles and Battle+ are switched on and turn gold in the row of buttons" width="440"></p>

**Weakness badges.** Aim a spell or item with an element and each enemy's button says how it takes
it: **Weak ×2** in gold, Half, Immune or Absorbs. Every level of a spell counts, so Fire, Fira and
Firaga all show it.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/weakness-badges.gif" alt="Animation on an iPhone Duo: Aerith picks Fire and all three Kalm Fangs show Weak ×2 in gold" width="300"></p>

**Big target buttons.** When you aim, the side the action is meant for gets the big buttons: the
enemies for attacks and attack magic, the party for Cure, Potion and the like. The other side
stays small and can still be picked. As on Android 2.0.25.

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/big-targets-duo.png" alt="Aiming at the last Kalm Fang on an iPhone Duo: a big enemy button, with Cloud, Aerith and Tifa small below it" width="300"></p>

**A scrolling battle header.** With more than two enemies, their names and health scroll by in
the header instead of making the panel taller.
[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.10)

<p align="center"><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.10/battle-ticker.gif" alt="Animation: three Kalm Fangs and their HP scroll across the battle header" width="440"></p>

</details>

<details>
<summary><b>0.9.1</b>: Direct battle taps</summary>

**Direct battle taps.** Tapping a target, a command, a spell, an item or a party member on the
status panel now goes straight there instead of stepping the game's cursor one press at a time.
OK casts on everyone an All spell aims at; tapping one member casts on just them. Party strips have
a gold outline when a member is ready to choose and a red one once their command is waiting to act.
Enemies that run away, like the Prowler, leave the panel.
[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.9.1)

</details>

<details>
<summary><b>0.9</b>: Ready-made mod setups, mod profiles, HDR highlights</summary>

**Ready-made setups.** Mods › Ready-made Setups has four mod lists put together as a whole, from
FF7Recomp for Android 2.0: **Remastered** (voices, remastered music, new models and textures,
upscaled movies), **Remastered Lite** (about 1 GB), **Chibi** and **Original game**. Pick one and it
becomes a profile of its own, with its mods in the right order; missing ones download and switch on
in their places as they finish.

<p><img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.9/setups-use.gif" alt="Animation: using the Remastered Lite setup, which becomes a profile and starts its downloads" width="280"> <img src="https://raw.githubusercontent.com/eepykith/ff7-recomp-ios/main/docs/media/0.9/profiles-switch.gif" alt="Animation: switching mod profiles on the Mods page" width="280"></p>

**Mod profiles.** Keep several mod lists, each with its own load order, switches and options, and
switch between them on the Mods page: a full overhaul for one playthrough, the original look for
another. Mods are stored once, so a profile takes no extra room.

**HDR highlights.** Settings › Display › HDR highlights: on an HDR screen, spells, Mako and other
bright, colourful light shine brighter than white; the rest of the picture stays as it was.
[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.9)

</details>

<details>
<summary><b>0.8</b>: RetroAchievements, screen filters, a new battle panel</summary>

**RetroAchievements.** Sign in under Settings › Achievements and FF7's RetroAchievements set
unlocks on your account as you play (Casual). Settings lists the ones this version can unlock, with
those you have. **A Steam achievements list** too, with icons, under the same page.

<p align="center">
  <img src="docs/media/0.8/ra-achievements-list.png" alt="Settings, Achievements: Can unlock here lists the RetroAchievements this version can track, such as Score One for the Planet and The Great Escape, with their points" width="300">
  <img src="docs/media/0.8/steam-achievements-list.png" alt="Steam Achievements: 3 of 31 on Steam, each with its icon, a green tick on First Blood and Breaking New Ground" width="300">
</p>
<p align="center"><sub>RetroAchievements this version can unlock, and the Steam achievements list. Taken in 0.8</sub></p>

**Screen filters.** Settings › Display › Screen filter: CRT, Scanlines or LCD grid, changed right
away.

<p align="center">
  <img src="docs/media/0.8/screen-filter-menu.png" alt="Settings, Display: the Screen filter menu open with Off, CRT, Scanlines and LCD grid" width="360">
  <img src="docs/media/0.8/scanlines-closeup.png" alt="Scanlines over a battle on the world map, close up" width="300">
</p>
<p align="center"><sub>The Screen filter menu, and Scanlines in a battle, close up. Taken in 0.8</sub></p>

**A new battle panel.** In battle the Auto tab now opens the commands on each turn, laid out and
coloured as in FF7Recomp for Android 2.0.30, so each character's buttons stay in the same places.
The game's cursor is a gold outline through the whole battle menu, with a pointing hand you can
turn off. Enemy details moved to their own **Enemy Info** tab. Enemies stay on the panel until they
dissolve, and HP waits for the damage numbers. Settings is tidier: **Achievements** and **Saves**
pages.
[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.8)

<p align="center">
  <img src="docs/media/0.8/battle-commands-auto.gif" alt="Animation, with an external controller so the status panel fills the width: commands in Auto on the iPhone Duo; the gold cursor and the hand move through the targets and Aerith's Magic" width="300">
  <img src="docs/media/0.8/auto-enemy-info-to-commands.gif" alt="Animation, with the on-screen pad: between turns the Auto tab shows the enemies, then Tifa's commands come up on her turn" width="300">
</p>
<p align="center"><sub>Left: an external controller, so the panel fills the width. Right: the on-screen pad. Taken in 0.8</sub></p>

</details>

<details>
<summary><b>0.7</b>: A status panel with tabs, missable warnings, engine fixes (with 0.7a to 0.7c)</summary>

**A status panel with tabs.** Upright on the iPhone Duo (or an iPad), the panel has Auto,
Commands, Materia, Items and Key items. In battle, Auto shows each enemy as Sense would tell it:
weaknesses, what it absorbs, steal, drops and morph, immunities and status. The battle menu moved
to Commands, whose tab pulses gold on a character's turn. **Missable warnings**: a gold strip says
what can still be picked up before you leave a place, without spoilers. The panel is wider too.

**Engine fixes from FF7Recomp for Android 2.0.14 to 2.0.27.** No more crash when two mods change
a field's models; long mod animations stay visible at 60 and 120 FPS; accented letters on the
panel; sound mod fixes. **Keep normal speed** skips a few frames when the device can't keep up, so
the game doesn't slow down. Advanced lighting reads FFNx's lighting table at last (no shadows
through floors), with a **Shadow detail** setting.
[Release notes →](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.7)

<p align="center">
  <img src="docs/media/panel-auto-enemy-details.png" alt="iPhone Duo upright in a battle with two Moth Slashers: the Auto tab on the status panel shows Moth Slasher x2, level 13, weak to Lightning, Carbon Bangle to steal, no drops, its immunities, and the party's HP below" width="240">
  <img src="docs/media/panel-materia-tab.png" alt="The Materia tab on Shinra Bldg. 67F: each member's equipped materia, such as Elemental, Poison, All, Ice, Lightning and Restore, with level stars and AP to the next level" width="240">
  <img src="docs/media/panel-missables-list.png" alt="The Auto tab's gold Can be missed here: 3 strip opened on Shinra Bldg. 67F, listing what to pick up before leaving the Shinra Building" width="240">
</p>
<p align="center">
  <img src="docs/media/panel-tabs-tour.gif" alt="Animation: on Shinra Bldg. 67F the status panel goes from Auto with the party to Materia, scrolled through each member's materia, then Items in two columns with counts, and Key items" width="300">
  <img src="docs/media/battle-auto-to-commands.gif" alt="Animation: in battle the Auto tab shows the Moth Slashers' details; on Tifa's turn the panel switches to Commands, Steal is tapped and Tifa tries to steal, then Cloud's commands come up" width="300">
</p>
<p align="center"><sub>Taken in 0.7</sub></p>

**Fixes after 0.7:**

- [**0.7c**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.7c): the game no longer crashes when the world map first loads after Midgar.
- [**0.7b**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.7b): the status panel no longer lists a nameless "#3" target in the Rufus fight.
- [**0.7a**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.7a): an enemy that takes a defeated one's place, such as the Heli Gunner in the Shinra HQ elevator, shows on the status panel.

</details>

<details>
<summary><b>0.6.2 and earlier</b>: battle commands on the panel, the Windows Builder, iPad, Steam Cloud, achievements and more</summary>

| Version | Highlights |
| --- | --- |
| [**0.6.2**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.6.2) | Battle menu colors: enemy targets red, the party blue; Limit pink and pulsing when ready |
| [**0.6.1**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.6.1) | Battle menu targets no longer cycle in fights with several enemies (engine core with learned target moves) |
| [**0.6**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.6) | Battle commands on the status panel: commands, Magic, Summon, Item, Limit and targets as touch buttons that steer the game's own menu (engine core with faster touch steering) |
| [**0.5.6**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.5.6) | Steam Cloud: deleted saves stay deleted, no save swaps after Play; Mac Builder keeps a sign-in the Keychain refused; Windows QR sign-in survives a reconnect |
| [**0.5.5**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.5.5) | FF7Recomp Builder for Windows (finds the game in Steam, its own compiler and Python, Steam sign-in code for achievements); both Builders say they need the 2026 Steam re-release |
| [**0.5.4**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.5.4) | Screen glow and reflection from a small blurred copy (engine core with a Metal present hook): steady 120 FPS on the iPhone Duo; Back in the guide |
| [**0.5.3a**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.5.3a) | Enemy health bars on the status panel match the battle screen (engine core 1.1.3) |
| [**0.5.3**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.5.3) | iPad: the whole screen upright and sideways (Stretch to fill on by default), screen reflection; "iPad" in the app's text; welcome and Settings fixes |
| [**0.5.2**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.5.2) | Big mods install (engine core 1.1.2); a room check before downloading; clear failures; mod storage on the Mods screen |
| [**0.5.1a**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.5.1a) | Stretch to fill in 4:3 and upright: no black bars |
| [**0.5.1**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.5.1) | Mod Trimmer; mod caches cleared after updates; movie skips no longer soft-lock (engine core 1.1.1); the logo over Midgar on the home screen |
| [**0.5**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.5) | Engine core 1.1 with 63 fixes and features from FF7Recomp for Android; Game boosters, rumble, Always run, 60/30 FPS, stretch to fill, Advanced lighting, volumes |
| [**0.4.1**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.4.1) | Steam Cloud saves, shared with the PC game or FF7Recomp devices only |
| [**0.4**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.4) | Steam achievements with an unlock banner (sign in with the Builder's code); home screen art from your opening movie; a welcome screen |
| [**0.3.7a**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.3.7a) | Small fixes: Steam download stays in its folder; a mod that can't be deleted keeps its place |
| [**0.3.7**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.3.7) | Original frame rate rests between frames (a quarter of a core instead of a whole one); heat in Performance stats |
| [**0.3.6**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.3.6) | 60 FPS at a steady 60 and 120 FPS at 120 (frame pacing); frame timing in Performance stats |
| [**0.3.5a**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.3.5a) | Small fixes: clearer Display settings |
| [**0.3.5**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.3.5) | Builder without Xcode (its own clang, lld and Python); the game in its own library; Performance stats |
| [**0.3.4**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.3.4) | Reflection strength (10–200%); screen glow in the bars around the picture |
| [**0.3.3**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.3.3) | Screen reflection on the iPhone Duo |
| [**0.3a**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.3a) | Widescreen; the Builder downloads the game from Steam |
| [**0.2.x**](https://github.com/eepykith/ff7-recomp-ios/releases/tag/v0.2.0) | The first Builder; Get Mods; 60 and 120 FPS; Share logs; the guide reader |

</details>

Every release, with its notes and downloads: [Releases](https://github.com/eepykith/ff7-recomp-ios/releases).

---

## How it works

- **Static recompilation.** The PC game's `ff7_en.exe` (32-bit x86) is translated to C ahead of
  time and compiled for ARM64 into the app's game library (`Frameworks/libff7_guest.dylib`).
  Windows is replaced by a thin host layer, and the game's memory lives in a 4 GB-aligned window.
- **Rendering and audio.** [FFNx](https://github.com/julianxhokaxhiu/FFNx) draws through bgfx on
  **Metal**; movies play through FFmpeg, music through SoLoud, and sound effects through CoreAudio.
- **The Builder.** Your Mac or Windows PC translates and compiles the game with the Builder's own clang and lld
  (built from LLVM's source) and Python, then links it against a ready-made app. No Apple SDK and
  no Xcode are involved, and the Builder carries no game code.
- **The core** comes from the Android port, fetched pinned and patched for Apple (`tools/`,
  `patches/`).

Building from source: **[`docs/BUILDING.md`](docs/BUILDING.md)**.

---

## Credits

FF7Recomp for iOS stands on the work of these projects and people.

**[FFNx](https://github.com/julianxhokaxhiu/FFNx)** — rendering, movies, timing fixes and the
modding surface; the next-generation FINAL FANTASY VII / VIII modding platform (GPL-3.0). FFNx
continues [FF7_OpenGL](https://github.com/Aali132/ff7_opengl) by
[Aali](http://forums.qhimm.com/index.php?topic=14922.0). Its core team, as listed by the project:
[Julian Xhokaxhiu](https://github.com/julianxhokaxhiu),
[Tang-Tang Zhou](https://github.com/tangtang95),
[Jérôme Arzel](https://github.com/myst6re) and
[CosmosXIII](https://github.com/CosmosXIII). More contributors and earlier Qhimm-era work are
credited in [FFNx's own README](https://github.com/julianxhokaxhiu/FFNx#credits).

**[FF7Recomp for Android](https://github.com/bhuiyah/ff7-recomp-android)** — the
static-recompilation core this port is built on. Its Apple fork,
[FF7Recomp Core for Apple](https://github.com/eepykith/ff7recomp-core), is this app's engine.

**The Builder** uses [LLVM](https://llvm.org/)'s clang and lld (Apache 2.0 with LLVM exceptions),
[CPython](https://www.python.org/) from
[python-build-standalone](https://github.com/astral-sh/python-build-standalone) (PSF licence),
[Capstone](https://www.capstone-engine.org/) and [pefile](https://github.com/erocarrera/pefile)
for the translation. Its Steam download follows [SteamKit2](https://github.com/SteamRE/SteamKit)'s
protocol and the Android port's use of [JavaSteam](https://github.com/Longi94/JavaSteam), with
message definitions from [SteamDatabase/Protobufs](https://github.com/SteamDatabase/Protobufs), and
unpacks Steam's files with the [LZMA SDK](https://www.7-zip.org/sdk.html)'s decoder (public domain)
and [Zstandard](https://github.com/facebook/zstd)'s (BSD). The Windows Builder's window is a
[.NET](https://dotnet.microsoft.com/) app (MIT) that signs in to Steam with
[SteamKit2](https://github.com/SteamRE/SteamKit) (LGPL-2.1) and draws its QR codes with
[QRCoder](https://github.com/codebude/QRCoder) (MIT).

**The engine** also uses [bgfx](https://github.com/bkaradzic/bgfx),
[FFmpeg](https://ffmpeg.org/) and [SoLoud](https://solhsa.com/soloud/).

---

## Legal

FF7Recomp for iOS is **GPL-3.0** ([`LICENSE`](LICENSE)), like FFNx and the Android port.

You need your own Steam copy of FINAL FANTASY VII. Builds that include the game are for your own
devices only and must not be distributed. Not affiliated with or endorsed by Square Enix.
FINAL FANTASY is a trademark of Square Enix. **Sideload only — not on the App Store.**

<p align="center">
  <sub>FF7Recomp for iOS · a fan project · made with care for one of the great games</sub>
</p>
