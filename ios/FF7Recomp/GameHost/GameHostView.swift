import AVFoundation
import GameController
import SwiftUI

/// Play surface. FF7MetalView presents a CAMetalLayer that FFNx draws into once the lifted game
/// is linked (FF7RecompBundled); without it the layer clears to a status color.
///
/// The Metal view is sized to the game's picture, 4:3 or 16:9 (PlayLayout, AspectMode), with
/// the on-screen pad in the columns beside it. When the screen changes size (iPhone Duo folding, split screen) the view
/// follows and FFNx resets its swapchain to the new size (FF7_IOS_SURFACE_RESIZE).
///
/// Landscape only on phone-shaped screens. The iPhone Duo may also turn upright while its hinge
/// is open or half open (the hinge status, iOS 27.1), with the picture on top and the pad below;
/// shut, it goes back to landscape on the outer screen. Without a hinge, a large screen near 4:3
/// (an iPad) may turn upright too.
/// Boots when the Metal layer is wider than tall, which the 4:3 picture is either way.
struct GameHostView: View {
    let gameDir: String?

    @State private var status = "Starting…"
    @State private var showStatus = true
    @State private var booted = false
    @State private var confirmQuit = false
    @State private var reporting = false
    /// Quit is sending the saves to Steam Cloud first.
    @State private var quitting = false
    /// The game runs on, still on screen (the scene is inactive), until the resume state is
    /// taken at its next frame (ResumeState); at most half a second.
    @State private var resumeHold = false
    @State private var lastResumeSave = Date.distantPast
    /// Picking up where the player left off: the cover over the way there (ResumeCover).
    @State private var resumeCover = ResumeState.launching
    /// true while the iPhone Duo's hinge is open or half open, false while shut; nil without a hinge.
    @State private var hingeOpen: Bool?
    @AppStorage("screenReflection") private var screenReflection = true
    @AppStorage("reflectionStrength") private var reflectionStrength = 1.5
    @AppStorage("screenGlow") private var screenGlow = false
    @AppStorage(GameOptions.Key.stretch) private var stretch = false
    @AppStorage(GameOptions.Key.sideBySide) private var sideBySide = false
    @AppStorage(GameOptions.Key.swapSides) private var swapSides = false
    @State private var controller = Self.hasGamepad()
    @AppStorage(TouchPadMode.key) private var touchPadMode = TouchPadMode.auto
    @State private var companion = CompanionSnapshot.empty
    @State private var note: String?
    /// The achievement banner at the top of the picture: "Achievement unlocked" and its name.
    @State private var unlocked: (name: String, points: Int)?
    /// The Enemy Skill note at the start of a battle (EnemySkills.swift).
    @State private var eskillNote: String?
    @AppStorage(EnemySkills.alertsKey) private var eskillAlerts = true
    @Environment(\.scenePhase) private var scenePhase
    /// A call (or another app's alarm, Siri) has taken the audio.
    @State private var audioInterrupted = false
    /// The guide in the status panel's place (upright on the iPhone Duo).
    @State private var guideInPanel = false
    /// The guide full screen over the paused game (no status panel on this screen).
    @State private var guideFull = false
    /// Settings › Status panel › Battle tray (BattleTray.swift).
    @AppStorage(GameOptions.Key.battleTray) private var battleTray = true
    /// In battle: the battle tray is up.
    @State private var trayUp = false
    /// Its handle put it away for this turn; back on the next one.
    @State private var trayHidden = false
    /// Settings › Single Screen Mode › Side tray, and which edge it opens from.
    @AppStorage(GameOptions.Key.sideTray) private var sideTrayOn = true
    @AppStorage(GameOptions.Key.sideTrayRight) private var sideTrayRight = false
    /// Settings › Single Screen Mode › Enemy HP.
    @AppStorage(GameOptions.Key.battleHud) private var battleHud = true
    /// Settings › Single Screen Mode › Enemy HP › Always show.
    @AppStorage(GameOptions.Key.battleHudAlways) private var battleHudAlways = false
    /// The side tray is out, swiped in from its edge (BattleTray.swift).
    @State private var sideTray = false
    /// The story is in a stretch with things that can be missed: the side tray's handle glows.
    @State private var missablesHere = false
    @AppStorage(Missables.enabledKey) private var missablesOn = true
    /// TV mode: a TV is connected; the game plays there and this screen keeps the panel and pad.
    @ObservedObject private var tv = TVScreen.shared

    var body: some View {
        GeometryReader { safeGeo in
            let safe = safeGeo.safeAreaInsets
            GeometryReader { geo in
                // Screen reflection: the iPhone Duo upright with its hinge open; an iPad upright,
                // or in landscape when the picture leaves a band below it (it then keeps to the top)
                let iPad = hingeOpen == nil && PlayOrientation.allowsPortrait(geo.size, hingeOpen: nil)
                let side = GameOptions.panelSide(sideBySide: sideBySide, swap: swapSides)
                let onTV = tv.connected
                let reflectBelow = screenReflection && iPad && !stretch && side == nil && !onTV   // Stretch to fill and Side by side win
                    && PlayLayout.reflectsInLandscape(size: geo.size, aspect: AspectMode.playing.ratio)
                let layout = PlayLayout(size: geo.size, safe: safe,
                                        padHidden: touchPadMode.hidesPad(controller: controller),
                                        aspect: AspectMode.playing.ratio,
                                        pictureAtTop: reflectBelow, fold: !iPad, sideBySide: side, tv: onTV)
                let beside = layout.panelSide != nil
                // the battle tray: landscape with no status panel on screen, and no controller
                let trayAllowed = battleTray && layout.panel == nil && !controller && geo.size.width > geo.size.height
                let trayShown = trayAllowed && trayUp && !trayHidden
                // Enemy HP all battle long (Always show): landscape, no status panel on screen;
                // a controller or the battle tray off doesn't hide it
                let hudAlways = battleHud && battleHudAlways && layout.panel == nil && geo.size.width > geo.size.height
                // the side tray: landscape with no status panel or deck on screen
                let sideTrayAllowed = sideTrayOn && layout.panel == nil && layout.deck == nil && geo.size.width > geo.size.height
                ZStack(alignment: .topLeading) {
                    Color.black

                    let reflect = !onTV && (reflectBelow
                        || (screenReflection && (hingeOpen == true || iPad) && layout.panel != nil && !beside))
                    // Settings › Display › Stretch to fill: the 16:9 picture widened to the whole
                    // screen on its side (no bars, no glow)
                    let fill = stretch && AspectMode.playing == .widescreen && layout.panel == nil && !reflect
                    // upright with the status panel: the picture keeps the top half and is widened
                    // to the screen's edges (4:3 leaves narrow side bars there otherwise)
                    let fillWidth = stretch && layout.panel != nil && !beside && layout.picture.width < geo.size.width
                    let glow = screenGlow && !reflect && !fill && !fillWidth && !beside ? Self.glowScale(picture: layout.picture, in: geo.size) : 0
                    if onTV && TVScreen.pretend, let panel = layout.panel {
                        // -FF7TVMode with no TV: the game still needs somewhere to draw; a speck behind the panel
                        MetalSurfaceView()
                            .frame(width: 8, height: 6)
                            .offset(x: panel.minX + 20, y: panel.minY + 20)
                    }
                    if !onTV {      // on the TV instead (TVRootView)
                        MetalSurfaceView(reflection: reflect, glowScale: glow)
                            .frame(width: layout.picture.width, height: layout.picture.height)
                            .scaleEffect(x: fill || fillWidth ? geo.size.width / max(layout.picture.width, 1) : 1,
                                         y: fill ? geo.size.height / max(layout.picture.height, 1) : 1)
                            .offset(x: fill || fillWidth ? (geo.size.width - layout.picture.width) / 2 : layout.picture.minX,
                                    y: fill ? (geo.size.height - layout.picture.height) / 2 : layout.picture.minY)
                    }
                    // the starting status over the picture, or over the panel's top with the picture
                    // on the TV; the achievement and Enemy Skill banners go to the TV with the picture
                    // (TVRootView)
                    let bannersOnTV = onTV && !TVScreen.pretend
                    let banners = onTV ? (layout.panel ?? layout.picture) : layout.picture

                    // Screen glow: FF7MetalView draws a small, blurred and dimmed copy of the picture
                    // behind it, enlarged over the bars (nothing is laid over the game's layer, so it
                    // stays opaque and goes straight to the display)

                    if reflect {
                        // FF7MetalView draws the mirrored copy just below the picture, already blurred
                        // (a small copy, about 30 times a second); fade it here
                        let top = layout.picture.maxY
                        let light = touchPadMode.hidesPad(controller: controller)
                        ZStack {
                            // strength 1 is the original look (1.5 is the default); lower values darken it toward nothing.
                            // Above 1 the top veil fades out by 1.5, then the bottom eases to half black by 2.
                            let base = light ? 0.25 : 0.45
                            let strength = min(max(reflectionStrength, 0.1), 2.0)
                            let topVeil = strength <= 1 ? 1 - strength * (1 - base)
                                                        : base * max(0, 1.5 - strength) / 0.5
                            let bottomVeil = strength <= 1.5 ? 1.0 : 1 - (strength - 1.5)
                            LinearGradient(colors: [.black.opacity(topVeil), .black.opacity(bottomVeil)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                        .frame(width: geo.size.width, height: max(0, geo.size.height - top))
                        .offset(x: 0, y: top)
                        .allowsHitTesting(false)
                    }

                    if showStatus {
                        Text(status)
                            .font(.caption.monospaced())
                            .foregroundStyle(.white)
                            .lineLimit(3)
                            .multilineTextAlignment(.center)
                            .padding(8)
                            .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
                            .frame(width: banners.width)
                            .offset(x: banners.minX, y: banners.minY + 8)
                            .transition(.opacity)
                            .zIndex(10)   // over the panel, where they sit with the picture on the TV
                    }

                    if let eskillNote, unlocked == nil, !bannersOnTV {
                        ESkillBanner(text: eskillNote)
                            .frame(width: banners.width)
                            .offset(x: banners.minX, y: banners.minY + 10)
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .allowsHitTesting(false)
                            .zIndex(10)
                    }

                    if let unlocked, !bannersOnTV {
                        AchievementBanner(name: unlocked.name, points: unlocked.points)
                            .frame(width: banners.width)
                            .offset(x: banners.minX, y: banners.minY + 10)
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .allowsHitTesting(false)
                            .zIndex(10)
                    }

                    if let panel = layout.panel, guideInPanel {
                        GuideView(compact: true, reserveTrailing: layout.panelReservesQuit ? 86 * layout.scale : 0) { guideInPanel = false }
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .frame(width: panel.width, height: panel.height)
                            .offset(x: panel.minX, y: panel.minY)
                    } else if let panel = layout.panel {
                        CompanionPanel(state: companion, reserveTrailing: layout.panelReservesQuit ? 88 * layout.scale : 0,
                                       reserveOutside: layout.panelSide == .right)   // pad hidden: quit and the guide button sit on the panel
                            .frame(width: panel.width, height: panel.height)
                            .overlay(alignment: .bottom) {
                                if let note {
                                    Text(note)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(Color(red: 1, green: 0.88, blue: 0.38))
                                        .padding(.horizontal, 10).padding(.vertical, 4)
                                        .background(.black.opacity(0.7), in: Capsule())
                                        .padding(.bottom, 6)
                                        .transition(.opacity)
                                }
                            }
                            .offset(x: panel.minX, y: panel.minY)
                    }
                    if let deck = layout.deck {
                        CompanionDeck(state: companion, columns: layout.deckColumns) { text in
                            withAnimation { note = text }
                            Task {
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                withAnimation { if note == text { note = nil } }
                            }
                        }
                        .frame(width: deck.width, height: deck.height)
                        .offset(x: deck.minX, y: deck.minY)
                    }

                    // with the battle tray up, the side tray and its edge stop just above it
                    let trayTop = (fill ? 0 : layout.picture.minY) + (fill ? geo.size.height : layout.picture.height) * 342 / 480
                    let sideTrayHeight = trayShown ? max(0, trayTop - 4) : geo.size.height
                    let sideInset = sideTrayRight ? safe.trailing : safe.leading
                    let inward: CGFloat = sideTrayRight ? -1 : 1     // the way a pull opens it
                    if sideTrayAllowed && !sideTray {
                        // a thin strip along its edge: a swipe in from it opens the side tray. Under
                        // the pad, quit and the guide, so their buttons there still take their touches
                        Color.clear
                            .frame(width: sideInset + 16, height: sideTrayHeight)
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 10).onEnded {
                                let pull = $0.translation.width * inward
                                if pull > 30 && pull > abs($0.translation.height) { openSideTray() }
                            })
                            .offset(x: sideTrayRight ? geo.size.width - sideInset - 16 : 0)
                    }

                    // the tray does what the pad would in the battle menu: the pad steps aside
                    // while it's up, and quit and the guide stay. So it does while the side tray
                    // is open, which is opened for a look and comes first
                    TouchPadView(layout: layout, guideOpen: guideInPanel && layout.panel != nil, onGuide: {
                        if layout.panel != nil { guideInPanel.toggle() } else { guideFull = true }
                    }, padHidden: trayShown || (sideTrayAllowed && sideTray)) { confirmQuit = true }

                    // Enemy HP: with the battle tray up, or the whole battle with Always show
                    if (trayShown || hudAlways) && battleHud && companion.mode == "battle" {
                        BattleHud(state: companion, picture: fill ? CGRect(origin: .zero, size: geo.size) : layout.picture)
                            .transition(.opacity)
                    }
                    if trayShown {
                        // the whole width, from the top of the game's own battle windows (y 342
                        // of 480) down, so it never covers the fighters, who the game keeps above
                        let drawn = fill ? CGRect(origin: .zero, size: geo.size) : layout.picture
                        let top = drawn.minY + drawn.height * 342 / 480
                        let height = max(0, geo.size.height - top)
                        // An iPhone Duo's outer screen: its camera is either in the top left corner,
                        // clear of the tray, which then starts at the very edge, or in the bottom
                        // right one, where the tray keeps its OK above it. That side's screen
                        // corners are round at the bottom then, so the left gets a margin.
                        let outer = geo.size.height < 520 && geo.size.width < geo.size.height * 1.6
                        BattleTray(state: companion, onHide: { withAnimation(.easeIn(duration: 0.25)) { trayHidden = true } },
                                   inset: EdgeInsets(top: 0, leading: !outer ? safe.leading : safe.trailing > 0 ? 6 : 0,
                                                     bottom: safe.bottom * 0.5, trailing: safe.trailing),
                                   cameraStrip: outer ? safe.trailing : 0)
                            .frame(width: geo.size.width, height: height)
                            .offset(x: 0, y: geo.size.height - height)
                            .transition(.move(edge: .bottom))
                            .zIndex(1)      // without one it drops behind the game as it leaves, and just vanishes
                    }

                    if sideTrayAllowed && !sideTray {
                        // the side tray's grab handle, halfway down its edge: a tap or a pull opens
                        // it. At the very edge on an iPhone Duo, whose camera is in a corner (its
                        // screens are under 1.5:1; known by shape, as the hinge may not have
                        // reported yet); on other iPhones (1.78:1 and up) the camera can be halfway
                        // down that edge, so it keeps clear
                        let clear = geo.size.width < geo.size.height * 1.6 ? 0 : sideInset
                        SideTrayHandle(glow: missablesHere, right: sideTrayRight)
                            .frame(width: 28, height: 96)
                            .contentShape(Rectangle())
                            .onTapGesture { openSideTray() }
                            .gesture(DragGesture(minimumDistance: 8).onEnded {
                                if $0.translation.width * inward > 20 { openSideTray() }
                            })
                            .offset(x: sideTrayRight ? geo.size.width - 28 - clear : clear, y: (sideTrayHeight - 96) / 2)
                            .transition(.opacity)
                            .zIndex(2)
                    }
                    if sideTrayAllowed && sideTray {
                        // a tap on the game beside it puts it away
                        Color.black.opacity(0.25)
                            .frame(width: geo.size.width, height: sideTrayHeight)
                            .contentShape(Rectangle())
                            .onTapGesture { closeSideTray() }
                            .transition(.opacity)
                            .zIndex(2)      // as the battle tray's: seen on the way out too
                        let width = min(400, geo.size.width * 0.45) + sideInset
                        SideTray(state: companion, onClose: closeSideTray, right: sideTrayRight, inset: sideInset)
                            .frame(width: width, height: sideTrayHeight)
                            .overlay(alignment: sideTrayRight ? .leading : .trailing) {
                                // the same handle on its inner edge: a tap or a push back closes it
                                SideTrayHandle(right: sideTrayRight)
                                    .frame(width: 28, height: 96)
                                    .contentShape(Rectangle())
                                    .onTapGesture { closeSideTray() }
                                    .offset(x: 14 * inward)
                            }
                            .offset(x: sideTrayRight ? geo.size.width - width : 0)
                            .transition(.move(edge: sideTrayRight ? .trailing : .leading))
                            .zIndex(3)
                    }
                }
                .task(id: trayAllowed) {
                    // the battle tray: up the whole battle, so it doesn't keep rising and dropping
                    // between turns (the party's outlines show whose turn it is, whose ATB fills
                    // and who has a command waiting). It makes way for the pad only while someone
                    // is in a window it doesn't draw (slot reels, ...), and drops when the battle
                    // ends. The panel's state twenty times a second in battle, four times outside
                    // it (to see one start).
                    guard trayAllowed else {
                        trayUp = false
                        return
                    }
                    var padSince: Date?
                    var lastWho = -1
                    while !Task.isCancelled {
                        let s = CompanionSnapshot.read()
                        let battle = s.mode == "battle"
                        if !(battle && s.bm.needsPad) { padSince = nil }
                        if battle && s.bm.needsPad {
                            // slot reels and the like: the tray would lie over them and hide the
                            // pad that stops them, so it makes way until that window closes
                            let since = padSince ?? Date()
                            padSince = since
                            if trayUp && Date().timeIntervalSince(since) > 0.1 {
                                withAnimation(.easeIn(duration: 0.2)) { trayUp = false }
                            }
                        } else if battle {
                            // put away with its handle: for this turn only, back on the next one
                            if s.bm.choosing {
                                if s.bm.who != lastWho { lastWho = s.bm.who; trayHidden = false }
                            } else {
                                lastWho = -1
                            }
                            if s != companion { companion = s }
                            if !trayUp { withAnimation(.spring(duration: 0.3)) { trayUp = true } }
                        } else if trayUp {
                            withAnimation(.easeIn(duration: 0.25)) { trayUp = false }
                            trayHidden = false
                            lastWho = -1
                        }
                        try? await Task.sleep(nanoseconds: battle ? 50_000_000 : 250_000_000)
                    }
                }
                .task(id: hudAlways) {
                    // Enemy HP with Always show: the battle's state when the battle tray isn't
                    // reading it (switched off, a controller, put away for the slot reels). Twenty
                    // times a second in battle, four outside it (to see one start).
                    while hudAlways && !Task.isCancelled {
                        let next = CompanionSnapshot.read()
                        if next.mode == "battle" || companion.mode == "battle" {
                            if next != companion { companion = next }
                        }
                        try? await Task.sleep(nanoseconds: next.mode == "battle" ? 50_000_000 : 250_000_000)
                    }
                }
                .task(id: sideTrayAllowed && missablesOn) {
                    // whether the story is in a missable stretch, once a second, for the handle
                    while sideTrayAllowed && missablesOn && !Task.isCancelled {
                        let s = CompanionSnapshot.read()
                        let here = s.mode != "battle" && Missables.at(s.gm) != nil
                        if here != missablesHere { missablesHere = here }
                        try? await Task.sleep(nanoseconds: 1_000_000_000)
                    }
                    missablesHere = false
                }
                .task(id: sideTray && sideTrayAllowed) {
                    // the side tray's state while it is out (live HP, statuses, switches)
                    while sideTray && sideTrayAllowed && !Task.isCancelled {
                        let next = CompanionSnapshot.read()
                        if next != companion { companion = next }
                        try? await Task.sleep(nanoseconds: next.mode == "battle" ? 50_000_000 : 100_000_000)
                    }
                }
                .task(id: layout.panel != nil) {
                    // the panel's state, ten times a second while it is on screen (twenty in
                    // battle, where the core refreshes it that often for the touch battle menu)
                    while layout.panel != nil && !Task.isCancelled {
                        let next = CompanionSnapshot.read()
                        if next != companion { companion = next }
                        try? await Task.sleep(nanoseconds: next.mode == "battle" ? 50_000_000 : 100_000_000)
                    }
                }
                .task {
                    // achievements unlocked while playing: a banner for each, a few seconds long
                    // (the first reading is where this session already is, so none repeats)
                    var seen: Int?
                    var announced = 0          // Enemy Skills already noted in this battle
                    while !Task.isCancelled {
                        let s = CompanionSnapshot.read()
                        // Enemy Skills to learn: a note when a battle starts (or a new enemy
                        // brings one in), once per skill per battle
                        if s.mode != "battle" {
                            announced = 0
                        } else if eskillAlerts, let text = ESkillBanner.text(s, skip: &announced) {
                            EventLog.write("E.Skill to learn: \(text)")
                            withAnimation(.spring(duration: 0.4)) { eskillNote = text }
                            Task {
                                try? await Task.sleep(nanoseconds: 5_000_000_000)
                                withAnimation(.easeIn(duration: 0.3)) { if eskillNote == text { eskillNote = nil } }
                            }
                        }
                        if let last = seen, s.achseq > last, !s.ach.isEmpty {
                            withAnimation(.spring(duration: 0.4)) { unlocked = (s.ach, s.achpts) }
                            Task {
                                try? await Task.sleep(nanoseconds: 4_000_000_000)
                                withAnimation(.easeIn(duration: 0.3)) { if unlocked?.name == s.ach { unlocked = nil } }
                            }
                        }
                        seen = max(seen ?? 0, s.achseq)
                        try? await Task.sleep(nanoseconds: 500_000_000)
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: Hotkey.sideTrayPressed)) { _ in
                    guard sideTrayAllowed else { return }
                    if sideTray { closeSideTray() } else { openSideTray() }
                }
                .onAppear {
                    lockOrientation(for: geo.size)
                    PadSettings.rememberInsets(safe, for: geo.size)
                }
                .onChange(of: geo.size) { PadSettings.rememberInsets(safe, for: geo.size) }
                .onChange(of: safe) { PadSettings.rememberInsets(safe, for: geo.size) }
                .onChange(of: allowsPortrait(geo.size)) { lockOrientation(for: geo.size) }
                .watchHinge { hingeOpen = $0 }
            }
            .ignoresSafeArea()
        }
        .background(Color.black)
        .background(TVAccessory().frame(width: 0, height: 0).allowsHitTesting(false))   // offers the TV its scene
        .overlay {
            if let cover = resumeCover {
                ResumeCover(info: cover.info, art: cover.art) {
                    withAnimation(.easeOut(duration: 0.35)) { resumeCover = nil; tv.resumeCover = nil }
                }
                .transition(.opacity)
                .onAppear { ResumeState.launching = nil }
            }
        }
        .overlay {
            if quitting {
                VStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text("Sending your saves to Steam Cloud…").foregroundStyle(.white)
                }
                .padding(24)
                .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .fullScreenCover(isPresented: $guideFull) {
            GuideView { guideFull = false }
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
        .onChange(of: guideFull) { updatePause() }
        .sheet(isPresented: $reporting) { ReportView() }
        .onChange(of: reporting) { updatePause() }
        .confirmationDialog("Quit the game?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit", role: .destructive) { quit() }
            Button("Report a Problem") { reporting = true }
        } message: {
            Text("FF7Recomp closes. Open it again to play. Progress since your last save is lost.")
        }
        .onAppear {
            tv.resumeCover = resumeCover   // before the game, so the TV never shows the logos
            tv.gameOpen = true
            EventLog.write("play view open\(tv.connected ? " (TV mode)" : "") \(EventLog.audioState())")
            PadInput.shared.startControllers()
        }
        .onChange(of: resumeCover != nil, initial: true) { _, up in PadInput.shared.hotkeysOff = up }
        .task { await bootWhenLandscape() }
        // Paused by another app's audio (a picture-in-picture video, music) while FF7Recomp is in
        // front: iOS sends nothing when that audio stops, so look once a second and take the
        // sound back once nothing else plays (a call still holds it: reclaiming fails then)
        .task(id: audioInterrupted) {
            while audioInterrupted, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard scenePhase == .active else { continue }
                let s = AVAudioSession.sharedInstance()
                if !s.isOtherAudioPlaying, !s.secondaryAudioShouldBeSilencedHint {
                    reclaimAudio(quiet: true)
                    updatePause()
                }
            }
        }
        #if DEBUG
        // FF7_TEST_INTERRUPT_AT=20: an audio interruption "began" 20 s in, with FF7Recomp in front
        // and nothing ended (another app's audio starting and stopping, as a PiP video does)
        .task {
            guard let at = Double(ProcessInfo.processInfo.environment["FF7_TEST_INTERRUPT_AT"] ?? "") else { return }
            try? await Task.sleep(for: .seconds(at))
            NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(),
                                            userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        }
        // FF7_TEST_SAVESTATE=s20,l30,l40,s50: save (s) or load (l) a state that many seconds after
        // the play view opens (simulator tests of save states without the status panel's buttons)
        .task {
            let steps = (ProcessInfo.processInfo.environment["FF7_TEST_SAVESTATE"] ?? "").split(separator: ",")
            var last = 0.0
            for step in steps {
                guard let kind = step.first, let at = Double(step.dropFirst()) else { continue }
                try? await Task.sleep(for: .seconds(max(0, at - last)))
                last = at
                ff7_ios_companion_command(kind == "l" ? 3 : 2)
            }
        }
        // FF7_TEST_BANNER=25: the unlock banner 25 s in, held up (screenshots of the banner)
        .task {
            guard let at = Double(ProcessInfo.processInfo.environment["FF7_TEST_BANNER"] ?? "") else { return }
            try? await Task.sleep(for: .seconds(at))
            withAnimation(.spring(duration: 0.4)) { unlocked = ("First Blood", 5) }
        }
        #endif
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidConnect)) { _ in
            controller = Self.hasGamepad()
        }
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in
            controller = Self.hasGamepad()
        }
        // Leaving the app, the app switcher, Control Center, a call: the game stops at its next
        // frame with its sound, and goes on where it was when FF7Recomp is back in front.
        .onChange(of: scenePhase) { oldPhase, _ in
            EventLog.write("scene \(scenePhase)")
            if scenePhase == .active { reclaimAudio() }
            // leaving the screen: the resume state first, while the game may still draw
            if oldPhase == .active && scenePhase == .inactive { saveResumeState() }
            if scenePhase == .background { finishResumeState() }
            // the game is paused (it stops at its next frame): send its saves to Steam Cloud
            // while iOS gives the app a little time
            if scenePhase == .background, Self.savesSync {
                let id = UIApplication.shared.beginBackgroundTask(withName: "Saves sync")
                Task {
                    await Self.uploadSaves(seconds: 20)
                    UIApplication.shared.endBackgroundTask(id)
                }
            }
            #if DEBUG
            // FF7_TEST_SUSPEND_INTERRUPT=1: as an iPhone does when it suspends the app (locking it),
            // an audio interruption "began" with no "ended" (the simulator sends none)
            if scenePhase == .background, ProcessInfo.processInfo.environment["FF7_TEST_SUSPEND_INTERRUPT"] == "1" {
                NotificationCenter.default.post(name: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(),
                                                userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
            }
            #endif
            updatePause()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let reason = (note.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt).map { " reason=\($0)" } ?? ""
            let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map { " options=\($0)" } ?? ""
            EventLog.write("audio interruption \(type == .began ? "began" : "ended")\(reason)\(options)")
            audioInterrupted = type == .began
            updatePause()
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) ?? 0
            EventLog.write("audio route change reason=\(reason) \(EventLog.audioState())")
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.silenceSecondaryAudioHintNotification)) { _ in
            EventLog.write("silence hint \(EventLog.audioState())")
        }
        .onChange(of: unlocked?.name) { tv.unlocked = unlocked }
        .onChange(of: eskillNote) { tv.eskillNote = eskillNote }
        .onChange(of: tv.connected) { _, on in EventLog.write(on ? "TV mode: the game on the TV" : "TV mode off: the game back here") }
        .onDisappear {
            tv.gameOpen = false
            tv.resumeCover = nil
            tv.unlocked = nil
            tv.eskillNote = nil
            PadInput.shared.stopControllers()
            ff7_platform_set_paused(0)
            EngineBridge.shutdown()
            OrientationLock.set(.all)
        }
    }

    /// Back in front after an audio interruption with no "ended": iOS sends "began" when it
    /// shuts the audio session of an app it suspends (locking the phone, going home) and never
    /// the matching "ended", which left the game paused for good. As Apple advises, take the
    /// session back on returning to the foreground: during a real call that fails and the game
    /// stays paused until the call's own "ended"; otherwise the interruption is over.
    private func reclaimAudio(quiet: Bool = false) {
        guard audioInterrupted else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            audioInterrupted = false
            EventLog.write("audio session back (no interruption ended came\(quiet ? "; the other audio stopped" : ""))")
        } catch {
            if !quiet { EventLog.write("audio session still taken: \(error.localizedDescription)") }
        }
    }

    private func updatePause() {
        // the full-screen guide pauses the game; the guide in the panel does not (the game is in view)
        let away = scenePhase == .background || (scenePhase == .inactive && !resumeHold)
        let pause = away || audioInterrupted || guideFull || reporting
        let was = ff7_platform_paused() != 0
        ff7_platform_set_paused(pause ? 1 : 0)
        if pause != was {
            EventLog.write("\(pause ? "paused" : "resumed") (scene \(scenePhase), call \(audioInterrupted), guide \(guideFull)) \(EventLog.audioState())")
        }
    }

    /// A controller the game can be played with (a full gamepad: d-pad, four face buttons,
    /// shoulders). Then the on-screen pad is not drawn, as on the AYN Thor.
    static func hasGamepad() -> Bool {
        // FF7_TOUCHPAD=1: as if no controller were connected (testing, a controller nearby)
        if ProcessInfo.processInfo.environment["FF7_TOUCHPAD"] == "1" { return false }
        return GCController.controllers().contains { $0.extendedGamepad != nil }
    }

    private func openSideTray() { withAnimation(.spring(duration: 0.3)) { sideTray = true } }
    private func closeSideTray() { withAnimation(.spring(duration: 0.3)) { sideTray = false } }

    private func allowsPortrait(_ size: CGSize) -> Bool { PlayOrientation.allowsPortrait(size, hingeOpen: hingeOpen) }

    private func lockOrientation(for size: CGSize) {
        PlayOrientation.lock(for: size, hingeOpen: hingeOpen)
    }

    /// Ends the game: the lifted game boots once per process (its guest memory is fixed), so
    /// it cannot stop and start again inside the app, and leaving its thread running kept its
    /// sound playing. Closing the app stops it all; the next launch starts fresh.
    /// The game boots once per process, so Quit ends the process. Not with exit(): its cleanup
    /// destroys the renderer's globals while the game thread is still drawing (that aborted on
    /// quit, after a crash report in the engine log). The game is paused first (it stops at a
    /// frame boundary, sound off), the logs are flushed, and the process ends without cleanup.
    /// Quit: the game pauses, its saves go to Steam Cloud (when on; at most 15 s), then it ends.
    /// Pick up where you left off (ResumeState): a save state as the app leaves the screen. Not
    /// while the game is already stopped (a call, the guide, a report: it could not reach its
    /// next frame), nor twice within 15 s (Control Center pulled down and up again).
    private func saveResumeState() {
        guard ResumeState.enabled, booted, !quitting, !resumeHold, resumeCover == nil, ff7_platform_paused() == 0,
              ["field", "world", "battle", "menu"].contains(CompanionSnapshot.read().mode),   // a game going, not the title
              Date().timeIntervalSince(lastResumeSave) > 15 else { return }
        lastResumeSave = Date()
        ff7_ios_resume_save()
        guard ff7_ios_savestate_status() == 2 else { return }
        resumeHold = true
        Task {
            var waited = 0
            while waited < 50 && ff7_ios_savestate_status() == 2 && scenePhase == .inactive {
                try? await Task.sleep(for: .milliseconds(10))
                waited += 1
            }
            resumeHold = false
            EventLog.write("resume state \(ff7_ios_savestate_status() == 2 ? "not taken yet" : "taken")")
            updatePause()
        }
    }

    /// In the background the game is stopped; the state taken is still being written: iOS
    /// gives the app a little time for it.
    private func finishResumeState() {
        guard ff7_ios_savestate_status() == 1 else { return }
        let id = UIApplication.shared.beginBackgroundTask(withName: "Resume state")
        Task.detached {
            var waited = 0
            while waited < 200 && ff7_ios_savestate_status() == 1 {
                try? await Task.sleep(for: .milliseconds(50))
                waited += 1
            }
            await UIApplication.shared.endBackgroundTask(id)
        }
    }

    private func quit() {
        ResumeState.discard(.standard)   // the player chose to stop: no "Continue where you left off?"
        guard Self.savesSync else { Self.quitGame(); return }
        quitting = true
        ff7_platform_set_paused(1)
        Task {
            _ = ff7_platform_wait_parked(500)
            await Self.uploadSaves(seconds: 15)
            Self.quitGame()
        }
    }

    /// Steam Cloud saves are on.
    private static var savesSync: Bool {
        SteamCloudSaves.current?.active == true
    }

    /// Sends the saves to Steam Cloud within `seconds`.
    private static func uploadSaves(seconds: Double) async {
        await SteamCloudSaves.atMost(seconds) {
            await SteamCloudSaves.current?.uploadBeforeLeaving(seconds: seconds)
        }
    }

    static func quitGame() {
        PadInput.shared.stopControllers()
        ff7_platform_set_paused(1)
        _ = ff7_platform_wait_parked(500)
        EngineBridge.shutdown()
        EventLog.write("quit")
        fflush(nil)
        usleep(100_000)     // the engine log's writer thread and the event log's queue drain
        _exit(0)
    }

    /// Waits (up to 3 s) for the Metal layer to report a landscape size, then boots once.
    private func bootWhenLandscape() async {
        guard !booted else { return }
        for _ in 0..<60 {
            var w: Int32 = 0, h: Int32 = 0
            _ = ff7_platform_window(&w, &h)
            if w > h && w > 0 { break }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        booted = true
        let probe = EngineBridge.probe(width: 1920, height: 1080, fps: 60)
        let result = EngineBridge.boot(gameDir: gameDir)
        status = result.message.isEmpty ? probe.message : result.message
        if result.booted {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            withAnimation { showStatus = false }
        }
    }
}

private extension GameHostView {
    /// How much the picture must grow about its centre to cover the whole screen; 0 when there are no bars.
    static func glowScale(picture: CGRect, in size: CGSize) -> CGFloat {
        guard picture.width > 1, picture.height > 1 else { return 0 }
        let bars = max(picture.minX, size.width - picture.maxX, picture.minY, size.height - picture.maxY)
        guard bars > 2 else { return 0 }
        // grow from the 4:3 middle, so movies and pictures the game keeps at 4:3
        // in widescreen (with their own black sides) still spread colour, not black
        let w = min(picture.width, picture.height * 4 / 3)
        let h = min(picture.height, picture.width * 3 / 4)
        let s = max(2 * picture.midX / w, 2 * (size.width - picture.midX) / w,
                    2 * picture.midY / h, 2 * (size.height - picture.midY) / h)
        return s * 1.02
    }
}

/// "Achievement unlocked", shown over the top of the picture for a few seconds.
struct AchievementBanner: View {
    let name: String
    let points: Int
    /// Read from across a room: TV type sizes.
    var onTV = false

    var body: some View {
        HStack(spacing: onTV ? 20 : 10) {
            Image(systemName: "trophy.fill")
                .font(onTV ? .system(size: 40) : .title3)
                .foregroundStyle(Color(red: 1, green: 0.82, blue: 0.3))
            VStack(alignment: .leading, spacing: 1) {
                Text("Achievement unlocked")
                    .font(onTV ? .system(size: 22, weight: .semibold) : .caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text(name)
                    .font(onTV ? .system(size: 30, weight: .semibold) : .callout.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
            }
            if points > 0 {
                Text("\(points)")
                    .font(onTV ? .system(size: 22, weight: .bold).monospacedDigit() : .caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.black)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color(red: 1, green: 0.82, blue: 0.3), in: Capsule())
            }
        }
        .padding(.horizontal, onTV ? 28 : 14).padding(.vertical, onTV ? 18 : 9)
        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.15)))
        .accessibilityElement(children: .combine)
    }
}
