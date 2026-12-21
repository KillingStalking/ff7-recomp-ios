import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @State private var confirmRemove = false
    @AppStorage(TouchPadMode.key) private var touchPadMode = TouchPadMode.auto
    @AppStorage(LauncherAppearance.key) private var appearance = LauncherAppearance.system
    @AppStorage(DpadStyle.key) private var dpadStyle = DpadStyle.ring
    @AppStorage(HotkeyMap.key) private var hotkeys = ""
    @State private var showButtons = false
    @State private var editLayout = false
    @State private var reporting = false
    @AppStorage("ff7.fpsStats") private var fpsStats = false
    @AppStorage(ResumeState.key) private var resumeState = true
    @AppStorage("screenReflection") private var screenReflection = true
    @AppStorage("reflectionStrength") private var reflectionStrength = 1.5
    @AppStorage("screenGlow") private var screenGlow = false
    @AppStorage(GameOptions.Key.stretch) private var stretch = false
    @AppStorage(GameOptions.Key.sideBySide) private var sideBySide = false
    @AppStorage(GameOptions.Key.swapSides) private var swapSides = false
    @AppStorage(GameOptions.Key.battleTray) private var battleTray = true
    @AppStorage(GameOptions.Key.sideTray) private var sideTray = true
    @AppStorage(GameOptions.Key.sideTrayRight) private var sideTrayRight = false
    @AppStorage(GameOptions.Key.battleHud) private var battleHud = true
    @AppStorage(GameOptions.Key.battleHudAlways) private var battleHudAlways = false
    @AppStorage(GameOptions.Key.screenFilter) private var screenFilter = ScreenFilter.off
    @AppStorage(GameOptions.Key.sharpen) private var sharpen = 0
    @ObservedObject private var shaders = RetroArchShaders.shared
    @AppStorage(GameOptions.Key.hdr) private var hdr = false
    @AppStorage(GameOptions.Key.lighting) private var lighting = false
    @AppStorage(GameOptions.Key.lightingOffInBattle) private var lightingOffInBattle = false
    @AppStorage(GameOptions.Key.shadowDetail) private var shadowDetail = 4096
    @AppStorage(GameOptions.Key.catchUp) private var catchUp = true
    @AppStorage(Missables.enabledKey) private var missables = true
    @AppStorage(EnemySkills.alertsKey) private var eskillAlerts = true
    @AppStorage(BattleMenuView.handKey) private var battleHand = true
    @AppStorage(GameOptions.Key.alwaysRun) private var alwaysRun = false
    @AppStorage(GameOptions.Key.autofire) private var autofire = false
    @AppStorage(GameOptions.Key.rumble) private var rumble = 0
    @AppStorage(GameOptions.Key.ownVolumes) private var ownVolumes = false
    @AppStorage(GameOptions.Key.musicVolume) private var musicVolume = 100
    @AppStorage(GameOptions.Key.sfxVolume) private var sfxVolume = 100

    var body: some View {
        Form {
            Section {
                NavigationLink { UserGuideView() } label: {
                    Label("User guide", systemImage: "book")
                }
            } footer: {
                Text("Every feature: what it does and how to use it, with a search. Works without internet.")
            }

            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(LauncherAppearance.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Appearance")
            } footer: {
                Text("System follows your \(Device.name)'s light or dark setting.")
            }

            Section {
                Picker(selection: $model.aspect) {
                    ForEach(AspectMode.allCases) { Text($0.label).tag($0) }
                } label: {
                    info("Picture", AspectMode.allCases.map { "\($0.label): \($0.detail)" }.joined(separator: "\n\n")
                         + "\n\nApplies the next time the game starts.")
                }
                Picker(selection: $model.frameRate) {
                    ForEach(FrameRate.allCases) { Text($0.label).tag($0) }
                } label: {
                    info("Frame rate", FrameRate.allCases.map { "\($0.label): \($0.detail)" }.joined(separator: "\n\n")
                         + "\n\nApplies the next time the game starts.")
                }
                Toggle(isOn: $catchUp) {
                    info("Keep normal speed", "When the \(Device.name) can't draw every frame in time (a heavy spell, a warm phone at 120 FPS), a few frames are skipped so the game doesn't slow down. It never skips while it keeps up.")
                }
                Toggle(isOn: $stretch) {
                    info("Stretch to fill", "In 16:9 the picture is widened to the whole screen, on its side, with no bars. In 4:3 the game also draws into the black bands it keeps at the top and bottom, so the picture meets the screen glow. Held upright with the status panel, the picture is widened to the screen's sides.")
                }
                Toggle(isOn: $lighting) {
                    info("Advanced lighting", "FFNx's real-time lighting and shadows. It looks better and works the GPU harder.")
                }
                if lighting {
                    // under Advanced lighting, set in to show it belongs to it
                    Toggle(isOn: $lightingOffInBattle) {
                        info("Off in battles", "Keeps advanced lighting for the field and the world map, and turns it off in battles.")
                    }
                    .padding(.leading, 20)
                    Picker(selection: $shadowDetail) {
                        Text("High").tag(4096)
                        Text("Medium").tag(2048)
                        Text("Low").tag(1024)
                    } label: {
                        info("Shadow detail", "Medium and Low draw softer shadows for less GPU work and heat.")
                    }
                }
                Picker(selection: $screenFilter) {
                    ForEach(ScreenFilter.allCases) { Text($0.label).tag($0) }
                } label: {
                    info("Screen filter", "CRT draws scanlines, a fine RGB mask and darker corners like an old TV. Scanlines draws the lines alone. LCD grid outlines each of the game's pixels like a handheld's screen. Changes right away. Off while a RetroArch shader is on: the shader draws the whole picture, and its presets have CRT, scanline and LCD looks of their own.")
                }
                .disabled(!shaders.preset.isEmpty)
                .onChange(of: screenFilter) { _, f in ff7_ios_set_screen_filter(Int32(f.rawValue)) }
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent {
                        Text(sharpen == 0 ? "Off" : "\(sharpen * 10)%").monospacedDigit()
                    } label: {
                        info("Sharpen", "Makes small details and text crisper without bright halos around edges, for hardly any work. Changes right away. Off while a RetroArch shader is on.")
                    }
                    Slider(value: Binding(get: { Double(sharpen) }, set: { sharpen = Int($0.rounded()) }), in: 0...10, step: 1)
                }
                .disabled(!shaders.preset.isEmpty)
                .onChange(of: sharpen) { _, v in ff7_ios_set_sharpen(Int32(v)) }
                NavigationLink {
                    RetroArchShadersView()
                } label: {
                    LabeledContent {
                        Text(shaders.preset.isEmpty ? "Off" : RetroArchShaders.label(shaders.preset))
                            .lineLimit(1)
                    } label: {
                        info("RetroArch shader", "RetroArch's shader presets from libretro's slang pack, such as CRT-Royale, on the game's picture. Download the pack and pick a preset there; each preset's own settings have sliders. Applies the next time the game starts.")
                    }
                }
                Toggle(isOn: $hdr) {
                    info("HDR highlights", "The brightest light in the game, such as spells, Mako, fire and flashes, goes brighter than white on the \(Device.name)'s screen; the rest of the picture stays as it is. Uses a little more battery. Applies the next time the game starts.")
                }
                Toggle(isOn: $screenGlow) {
                    info("Screen glow", "Fills the black bars beside the picture with its blurred colours. Changes right away.")
                }
                Toggle(isOn: $screenReflection) {
                    info("Screen reflection", "A soft mirror of the game below it, on an iPhone Duo held upright (open or half-folded) and on an iPad held upright, or sideways in 16:9, where the picture then keeps to the top. Reflection strength sets how bright it is. Changes right away.")
                }
                if screenReflection {
                    LabeledContent("Reflection strength") {
                        Slider(value: $reflectionStrength, in: 0.1...2.0)
                            .frame(maxWidth: 180)
                        Text("\(Int((reflectionStrength * 100).rounded()))%")
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                            .frame(minWidth: 48, alignment: .trailing)
                    }
                }
            } header: {
                Text("Display")
            }

            Section {
                Toggle(isOn: $missables) {
                    info("Missable warnings", "When the story reaches a place with things you can't get later, a gold strip on the status panel says how many; tap it for the list. It opens by itself the first time. No spoilers: it only names places you're already in.")
                }
                Toggle(isOn: $eskillAlerts) {
                    info("Enemy Skill alerts", "In battle, with E.Skill materia equipped in the party, an enemy with a skill it hasn't learned gets a green mark on the status panel and the skill in its details, and a note shows over the game when the battle starts. The Extras tab lists all 24 and where to learn each.")
                }
                Toggle(isOn: $battleHand) {
                    info("Hand cursor in battle commands", "In battle, the Auto tab shows the commands on each turn, and the game's cursor is a gold outline there. With this on, the hand points at it too.")
                }
                Toggle(isOn: $sideBySide) {
                    info("Side by side", "Held sideways, the game sits on one side and the status panel with its buttons on the other, so you can play in landscape with it. The picture gets smaller to make room. The on-screen pad keeps a layout of its own for each side.")
                }
                if sideBySide {
                    Toggle(isOn: $swapSides) {
                        info("Swap sides", "The status panel on the left and the game on the right.")
                    }
                }
            } header: {
                Text("Status panel")
            } footer: {
                Text("The status panel shows on an iPhone Duo held upright, on an iPad, and with Side by side.")
            }

            if !sideBySide {
                Section {
                    Toggle(isOn: $battleTray) {
                        info("Battle tray", "The battle menu rises from the bottom on each turn: the party, Back and Switch, and the commands, spells and targets to tap, with enemies listed by name. It drops once the action is chosen, and the on-screen pad steps aside while it's up. Not shown with a controller.")
                    }
                    Toggle(isOn: $battleHud) {
                        info("Enemy HP", "With the battle tray up, each enemy's name and HP bar over the battle in the top-left corner (\"Grunt A\", \"Grunt B\" for twins). The one you're targeting turns gold.")
                    }
                    .disabled(!battleTray && !battleHudAlways)
                    if battleHud {
                        // under Enemy HP, set in to show it belongs to it
                        Toggle(isOn: $battleHudAlways) {
                            info("Always show", "Enemy HP stays up for the whole battle, not only while the battle tray is up: between turns, with the tray put away, with a controller, and with the battle tray off.")
                        }
                        .padding(.leading, 20)
                    }
                    Toggle(isOn: $sideTray) {
                        info("Side tray", "Swipe in from the edge, or tap the small handle there, for a tray over the side of the game. In battle it shows each enemy's weaknesses and what can be stolen or dropped; outside battle, the Extras tab. The status panel's buttons (Save, Load, Speed and the rest) sit at its bottom. Swipe it back or tap the game to close it.")
                    }
                    if sideTray {
                        Toggle(isOn: $sideTrayRight) {
                            info("On the right side", "The side tray and its handle are at the right edge of the screen instead of the left.")
                        }
                        .padding(.leading, 20)
                    }
                } header: {
                    Text("Single Screen Mode")
                } footer: {
                    Text("Held sideways with Side by side off, with the game on the whole screen.")
                }
            }

            Section {
                Picker(selection: $touchPadMode) {
                    ForEach(TouchPadMode.allCases) { Text($0.label).tag($0) }
                } label: {
                    info("On-screen pad", "A connected game controller plays the game either way; the on-screen pad and any controller work together.")
                }
                Button("Buttons shown…") { showButtons = true }
                HStack {
                    Button("Size and layout…") { editLayout = true }
                    Spacer()
                    InfoButton(title: "Size and layout", text: "Drag the pad's buttons where you want them and set their size. The layout is kept for each way you hold the \(Device.name), for each side with Side by side, and for playing on a TV.")
                }
                .buttonStyle(.borderless)
                Picker(selection: $dpadStyle) {
                    ForEach(DpadStyle.allCases) { Text($0.label).tag($0) }
                } label: {
                    info("D-pad style", "What the on-screen D-pad looks like: a ring, a cross, or four separate buttons. It works the same in each: slide your thumb to change direction, and between two directions for a diagonal.")
                }
                NavigationLink { HotkeysView() } label: {
                    LabeledContent {
                        let count = HotkeyMap(json: hotkeys).buttons.count
                        Text(count == 0 ? "None" : "\(count) set")
                    } label: {
                        info("Controller hotkeys", "One button of a game controller each for speed, slow motion, random battles, Battle+, saving and loading a state, and the side tray. The game no longer gets a button used here.")
                    }
                }
                Toggle(isOn: $alwaysRun) {
                    info("Always run", "Moving runs, and holding the run button walks. Applies the next time the game starts.")
                }
                Toggle(isOn: $autofire) {
                    info("Hold OK to repeat in battles", "In battle, keeping OK held presses it about five times a second. Applies the next time the game starts.")
                }
                Picker(selection: $rumble) {
                    Text("Off").tag(0)
                    Text("Light").tag(1)
                    Text("Strong").tag(2)
                } label: {
                    info("Rumble", "The \(Device.name) vibrates for quakes in the field and hits in battle. Applies the next time the game starts.")
                }
            } header: {
                Text("Controls")
            }

            Section {
                Toggle(isOn: $ownVolumes) {
                    info("Set the volumes here", "Off: the game's own Config menu sets the volumes. On: set music and sound effects here. Sound effects go up to 400% for quiet speakers; loud peaks are held back instead of crackling. Applies the next time the game starts.")
                }
                if ownVolumes {
                    volume("Music", $musicVolume, upTo: 100)
                    volume("Sound effects", $sfxVolume, upTo: 400)
                }
            } header: {
                Text("Sound")
            }

            Section {
                NavigationLink("Game boosters") { GameBoostersView() }
                Toggle(isOn: $resumeState) {
                    info("Pick up where you left off", "When FF7Recomp leaves the screen (Home, the app switcher, locking the \(Device.name)), the game makes a save state. If iOS closes the app while it's away, Play offers to continue from there. Quitting from the game's ✕ deletes it.")
                }
            } footer: {
                Text("Boosters: speed, random battles, Battle+, EXP, AP and Gil after battle, and Save anywhere.")
            }

            Section {
                NavigationLink { AchievementsSettingsView(model: model) } label: {
                    AchievementsStatusRow(steam: model.steam, ra: model.ra)
                }
                NavigationLink { SavesSettingsView(model: model) } label: {
                    SavesStatusRow(cloud: model.cloud)
                }
            } footer: {
                Text("Achievements: Steam and RetroAchievements. Saves: sync with Steam Cloud.")
            }

            Section("Game files") {
                LabeledContent("Files", value: model.hasFiles ? "Here" : "Not here")
                LabeledContent("Game build", value: model.hasGameCode ? Self.builtText : "Not built")
                Button("Game files…") { model.showSetup() }
                Button("Remove game files", role: .destructive) { confirmRemove = true }
                    .disabled(model.filesState == .missing)
            }

            Section {
                HStack {
                    LogShareButton()
                    Spacer()
                    InfoButton(title: "Share logs", text: "Packs the game's logs, this \(Device.name)'s model and iOS version, and your mods into a zip: attach it to a report on GitHub. Nothing is sent unless you share it. The logs are also in Files › On My iPhone › FF7Recomp › Logs.")
                }
                .buttonStyle(.borderless)
                Toggle(isOn: $fpsStats) {
                    info("Performance stats", "Adds the frame rate and the game's CPU time per frame to the log every 5 seconds, from the next time the game starts.")
                }
                Button { reporting = true } label: {
                    Label("Report a problem", systemImage: "exclamationmark.bubble")
                }
            } header: {
                Text("Help")
            }

            Section("About") {
                LabeledContent("Version", value: model.engineVersion)
                Text("Sideload only. You need your own Steam copy of FINAL FANTASY VII. Not affiliated with Square Enix.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            #if FF7_ONDEVICE_BUILDER
            Section {
                RepoButtons()
            } header: {
                Text("Get Updates in Your App Store")
            } footer: {
                Text("Adds FF7Recomp's repo to your app store, so it shows each new FF7Recomp and installs it over this one. Your game files, saves and mods stay; when an update changes the engine, FF7Recomp asks you to build the game again.")
            }
            #endif
        }
        .navigationTitle("Settings")
        .sheet(isPresented: $showButtons) { ButtonsShownView() }
        .sheet(isPresented: $reporting) { ReportView() }
        .fullScreenCover(isPresented: $editLayout) { PadLayoutEditor() }
        .confirmationDialog("Remove the game files?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove game files", role: .destructive) { model.removeFiles() }
        } message: {
            Text("ff7_en.exe and the data folder are deleted from this \(Device.name). Mods, saves and save states are kept.")
        }
    }
}

extension SettingsView {
    #if FF7_ONDEVICE_BUILDER
    static var builtText: String { "Built on this \(Device.name)" }
    #else
    static var builtText: String { "Built in" }
    #endif

    /// A setting's name with its ⓘ: tap it for what the setting does.
    func info(_ title: String, _ text: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
            InfoButton(title: title, text: text)
        }
    }

    func volume(_ name: String, _ value: Binding<Int>, upTo top: Int) -> some View {
        LabeledContent(name) {
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }),
                   in: 0...Double(top), step: 5)
                .frame(maxWidth: 180)
            Text("\(value.wrappedValue)%")
                .monospacedDigit()
                .frame(width: 48, alignment: .trailing)
        }
    }
}

/// A small ⓘ beside a setting; tapping it shows what the setting does in a popover, in place of
/// a long explanation under the section.
struct InfoButton: View {
    let title: String
    let text: String
    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            Image(systemName: "info.circle")
                .imageScale(.medium)
                .foregroundStyle(.tint)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("About \(title)")
        .popover(isPresented: $shown) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                Text(text).font(.subheadline)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding()
            .frame(width: 320)
            .presentationCompactAdaptation(.popover)
        }
    }
}

/// Settings > Share logs: zips the logs (LogBundle) and opens the share sheet.
struct LogShareButton: View {
    var title = "Share logs"
    @State private var zip: URL?
    @State private var error: String?

    var body: some View {
        Button {
            do { zip = try LogBundle.makeZip() } catch { self.error = error.localizedDescription }
        } label: {
            Label(title, systemImage: "square.and.arrow.up")
        }
        .sheet(item: $zip) { url in
            ShareSheet(items: [url]).ignoresSafeArea()
        }
        .alert("Couldn't pack the logs", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

/// The system share sheet (AirDrop, Save to Files, Mail, Messages, ...).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Settings > Buttons shown: which parts of the on-screen pad are drawn. A hidden button still
/// works on a game controller.
struct ButtonsShownView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PadSettings.shownKey) private var hiddenList = ""

    var body: some View {
        let shown = PadSettings.shown(hiddenList)
        NavigationStack {
            List {
                Section {
                    ForEach(PadElement.allCases) { el in
                        Toggle(el.label, isOn: Binding {
                            shown.contains(el)
                        } set: { on in
                            var s = shown
                            if on { s.insert(el) } else { s.remove(el) }
                            hiddenList = PadSettings.hiddenList(s)
                        })
                    }
                } footer: {
                    Text("Hidden buttons still work on a game controller.")
                }
            }
            .navigationTitle("Buttons shown")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Show all") { hiddenList = "" }.disabled(hiddenList.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// Settings' Achievements row: what's signed in.
private struct AchievementsStatusRow: View {
    @ObservedObject var steam: SteamAchievements
    @ObservedObject var ra: RetroAchievements
    var body: some View {
        let on = [steam.signedIn ? "Steam" : nil, ra.signedIn ? "RetroAchievements" : nil].compactMap { $0 }
        LabeledContent("Achievements", value: on.isEmpty ? "Off" : on.joined(separator: ", "))
    }
}

/// Settings' Saves row: where the saves sync.
private struct SavesStatusRow: View {
    @ObservedObject var cloud: SteamCloudSaves
    var body: some View {
        LabeledContent("Saves", value: cloud.active ? "Steam Cloud" : "This \(Device.name) only")
    }
}
