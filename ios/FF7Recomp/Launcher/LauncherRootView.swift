import SwiftUI

/// Root: game setup until the game files are here and the game is built in, then the launcher home.
struct LauncherRootView: View {
    @StateObject private var model = AppModel()
    @AppStorage(LauncherAppearance.key) private var appearance = LauncherAppearance.system

    var body: some View {
        Group {
            switch model.route {
            case .setup:
                if model.showsWelcome {
                    WelcomeView(model: model)
                        .transition(.opacity)
                } else {
                    GameSetupView(model: model)
                        .transition(.opacity)
                }
            case .home:
                LauncherHomeView(model: model)
                    .transition(.opacity)
            }
        }
        .animation(.default, value: model.route)
        .preferredColorScheme(appearance.colorScheme)
        // at every start, whichever screen it opens on: a player stuck in Game setup never gets
        // to the main menu, and needs the logs most
        .onAppear { LogBundle.refreshFolder() }
    }
}

/// Settings > Appearance: the launcher light, dark, or as the system is (the game is drawn
/// on black either way).
enum LauncherAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let key = "ff7.appearance"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct LauncherHomeView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var cloud: SteamCloudSaves
    /// The last session ended in a crash and we haven't offered its logs yet.
    @State private var crashOffer = false
    #if FF7_ONDEVICE_BUILDER
    @State private var updateSheet = false
    #endif
    @State private var crashZip: URL?
    @State private var crashReport = false
    /// After an update: what this version brings, once (WhatsNew.swift).
    @State private var whatsNew: WhatsNewItem?
    @AppStorage("ff7.crashOffered") private var crashOffered = ""
    @Environment(\.openURL) private var openURL
    @ObservedObject private var update = BuilderUpdate.shared

    init(model: AppModel) {
        self.model = model
        cloud = model.cloud
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HomeHero(art: model.homeArt, canPlay: model.canPlay && !model.syncingSaves) { model.play() }
                        .listRowInsets(EdgeInsets())
                    if model.syncingSaves {
                        HStack { ProgressView(); Text(model.cloud.active ? "Syncing your saves…" : "Getting your RetroAchievements…").foregroundStyle(.secondary) }
                    }
                }

                Section {
                    Button {
                        model.showSetup()
                    } label: {
                        Label("Game files", systemImage: "externaldrive")
                    }

                    NavigationLink {
                        ModsView(library: model.modLibrary, gameLanguage: nil)
                    } label: {
                        Label("Mods", systemImage: model.modsUnlocked ? "puzzlepiece.extension" : "lock.fill")
                    }
                    .disabled(!model.modsUnlocked)

                    NavigationLink {
                        SettingsView(model: model)
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }

                    #if FF7_ONDEVICE_BUILDER
                    // a newer FF7Recomp is out: SideStore installs it over this one
                    if let version = update.available {
                        Button {
                            // SideStore installs it; any other store (FlareStore, …): the choices
                            openURL(update.installLink) { accepted in
                                if !accepted { updateSheet = true }
                            }
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Update Available - v\(version)")
                                        .foregroundStyle(.primary)
                                    Text(update.ipa == nil
                                         ? "Tap to see what's new on GitHub."
                                         : "Tap to install it. Your game files, saves and mods stay.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "arrow.down.circle.fill").foregroundStyle(.green)
                            }
                        }
                    }
                    #else
                    // a newer Builder is out on GitHub: a tap opens its release
                    if let version = update.available {
                        Button {
                            openURL(update.page)
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Builder Update Available - v\(version)")
                                        .foregroundStyle(.primary)
                                    Text("Build FF7Recomp again with the new Builder to get it.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: "arrow.down.circle.fill").foregroundStyle(.green)
                            }
                        }
                    }
                    #endif
                } footer: {
                    if !model.modsUnlocked {
                        Text("Mods unlock once the game files are confirmed.")
                    }
                }
            }
            .navigationTitle("FF7Recomp")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .task { await update.check() }
            #if FF7_ONDEVICE_BUILDER
            .sheet(isPresented: $updateSheet) { AppUpdateSheet(update: update) }
            #endif
            .onAppear {
                LogBundle.refreshFolder()
                if LogBundle.lastSessionCrashed(), let id = LogBundle.crashID(), id != crashOffered {
                    crashOffered = id
                    crashOffer = true
                } else if !model.playing, let next = WhatsNew.pending {
                    whatsNew = WhatsNewItem(version: next.version, points: next.points)
                }
            }
            .sheet(item: $whatsNew, onDismiss: WhatsNew.markSeen) { item in
                WhatsNewView(version: item.version, points: item.points)
            }
            .alert("Continue where you left off?", isPresented: Binding(get: { model.resumeOffer != nil },
                                                                         set: { if !$0 { model.resumeOffer = nil } }),
                   presenting: model.resumeOffer) { _ in
                Button("Continue") { model.answerResume(true) }
                Button("Start Normally", role: .destructive) { model.answerResume(false) }
            } message: { info in
                Text("\(info.location.isEmpty ? "Your game" : info.location) · \(info.playTime) played · \(info.savedAt.formatted(.relative(presentation: .named))). FF7Recomp kept your place when it last left the screen. Start Normally deletes it.")
            }
            .alert("FF7Recomp closed unexpectedly", isPresented: $crashOffer) {
                Button("Share logs") { crashZip = try? LogBundle.makeZip() }
                Button("Report a Problem") { crashReport = true }
                Button("Not now", role: .cancel) {}
            } message: {
                Text("The game crashed last time. Its logs say where: send a report and they go with it, to help fix it.")
            }
            .alert("Steam Cloud saves", isPresented: Binding(get: { cloud.changed != nil },
                                                             set: { if !$0 { cloud.changed = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(cloud.changed ?? "")
            }
            .sheet(isPresented: $crashReport) { ReportView(afterCrash: true) }
            .sheet(item: $crashZip) { url in
                ShareSheet(items: [url]).ignoresSafeArea()
            }
            .navigationDestination(isPresented: $model.playing) {
                GameHostView(gameDir: model.paths.game.path)
            }
        }
    }
}

#Preview {
    LauncherRootView()
}

/// What's New, as the sheet's item.
private struct WhatsNewItem: Identifiable {
    let version: String
    let points: [WhatsNew.Point]
    var id: String { version }
}
