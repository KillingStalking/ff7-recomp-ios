import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// App-wide state: are the game files here, is the game built into this app, and the
/// services behind setup / launch / mods.
///
/// Setup: the game is built into the app by FF7Recomp Builder on a Mac, usually with the game
/// files too; without them the app asks for them (Find my FF7 folder). It confirms them, then Play.
@MainActor
final class AppModel: ObservableObject {
    enum Route { case setup, home }

    /// A long job on the game files (import, download, repair).
    struct Job: Equatable {
        var title: String
        var detail: String
        var fraction: Double?
    }

    @Published var route: Route
    /// The setup screen's Continue after a first build on this device: the welcome screen next.
    @Published private(set) var welcomeAfterBuild = false
    @Published private(set) var filesState: GameFiles.State = .missing
    @Published private(set) var job: Job?
    @Published var message: String?
    /// The play view is up (LauncherHomeView pushes GameHostView while this is true).
    @Published var playing = false
    /// Play found a state from when the game last left the screen (ResumeState): the launcher
    /// asks whether to pick up there, then answerResume(_:) goes on with Play.
    @Published var resumeOffer: ResumeState.Info?
    private var resumeChoice: Bool?
    /// The game's frame rate: FFNx's ff7_fps_limiter, written into FFNx.toml at Play.
    @Published var frameRate: FrameRate = (UserDefaults.standard.object(forKey: FrameRate.key) as? Int).flatMap(FrameRate.init(rawValue:)) ?? .standard {
        didSet { UserDefaults.standard.set(frameRate.rawValue, forKey: FrameRate.key) }
    }
    /// 4:3 or 16:9: FFNx's aspect_ratio, written into FFNx.toml at Play; the play view sizes the
    /// picture to match (PlayLayout).
    @Published var aspect: AspectMode = AspectMode.current {
        didSet { UserDefaults.standard.set(aspect.rawValue, forKey: AspectMode.key) }
    }

    let paths: AppPaths
    let files: GameFiles
    let modLibrary: ModLibrary
    /// Steam achievements (opt-in: only after signing in, Settings).
    let steam: SteamAchievements
    /// Steam Cloud saves (opt-in: Settings, once signed in to Steam).
    let cloud: SteamCloudSaves
    /// RetroAchievements, Casual (opt-in: only after signing in, Settings).
    let ra: RetroAchievements
    #if FF7_ONDEVICE_BUILDER
    /// Building the game on the device (FF7RecompOnDevice).
    let builder: OnDeviceBuilder
    #endif
    let homeArt: HomeArt
    /// Play is waiting for the saves to sync with Steam Cloud.
    @Published private(set) var syncingSaves = false
    private var cancelFlag = CancelFlag()
    private var downloadTask: Task<Void, Never>?

    var engineVersion: String { EngineBridge.version() }
    /// The game is compiled into this app (the Mac build).
    var hasGameCode: Bool { EngineBridge.hasGameCode || Self.previewLauncher }
    var hasFiles: Bool { filesState == .ready }
    var canPlay: Bool { hasFiles && hasGameCode }
    var isWorking: Bool { job != nil }
    /// The game files came inside the app (the Mac builder put them in the IPA).
    let filesBuiltIn = GameFiles.bundledGame != nil || AppModel.previewLauncher
    /// -FF7PreviewLauncher (debug builds, simulator): the launcher as a Builder IPA shows it, for
    /// looking at the welcome and home screens without the game built in (Play does nothing).
    #if DEBUG
    static let previewLauncher = ProcessInfo.processInfo.arguments.contains("-FF7PreviewLauncher")
    #else
    static let previewLauncher = false
    #endif

    init(paths: AppPaths = .standard) {
        GameOptions.registerDefaults()
        #if DEBUG
        ModTrimmer.dryRunAll(mods: paths.mods)
        #endif
        self.paths = paths
        files = GameFiles(paths: paths)
        modLibrary = ModLibrary(paths: paths)
        steam = SteamAchievements(paths: paths)
        cloud = SteamCloudSaves(steam: steam, paths: paths)
        ra = RetroAchievements(paths: paths)
        #if FF7_ONDEVICE_BUILDER
        builder = OnDeviceBuilder(paths: paths)
        #endif
        homeArt = HomeArt(paths: paths)
        route = .setup
        #if DEBUG
        SampleData.applyLaunchArguments(paths: paths, library: modLibrary)
        #endif
        UserFolders.prepare(paths: paths)
        refresh()
        // achievements the game unlocked go to Steam soon after (while playing too); this
        // reaches Steam only when some are waiting
        steam.sync()
        Task { [cloud] in await cloud.sync(why: "open") }
        Task { [weak self] in
            while true {
                try? await Task.sleep(nanoseconds: 120_000_000_000)
                guard let self else { return }
                self.steam.sync()
            }
        }
        // RetroAchievements unlocks go out every 15 s while playing (and before each start)
        Task { [weak self] in
            while true {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard let self else { return }
                if self.playing && self.ra.signedIn { await self.ra.sync() }
            }
        }
        // the first time, the setup screen shows the game files confirmed and Play
        route = canPlay && UserDefaults.standard.bool(forKey: Self.confirmedKey) ? .home : .setup
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-FF7Play") {
            DispatchQueue.main.async { [weak self] in self?.play() }
        }
        // -FF7ResumeCover: the play view with the resume cover up (no game: it stays 45 s)
        if ProcessInfo.processInfo.arguments.contains("-FF7ResumeCover") {
            ResumeState.launching = (ResumeState.Info(location: "Sector 7 Slums", playSeconds: 5025, savedAt: .now), homeArt.image)
            route = .home
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.playing = true }
        }
        #endif
    }

    nonisolated private static let confirmedKey = "ff7.gameFilesConfirmed"

    func refresh() {
        if filesBuiltIn { files.useBundledGame() }
        filesState = files.state()
    }

    // MARK: Game files

    /// Find my FF7 folder…
    func importFolder(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            message = error.localizedDescription
        case .success(let urls):
            guard let url = urls.first else { return }
            run(title: "Importing the game files") { files, progress, cancelled in
                try files.importFolder(url, progress: progress, cancelled: cancelled)
            }
        }
    }

    func cancelJob() {
        cancelFlag.set()
        downloadTask?.cancel()
    }

    /// Download from Steam (SteamGameFiles.swift): the game files the signed-in Steam account owns,
    /// with the screen kept on. Stop, or leaving the app, ends it; downloading again goes on
    /// where it was.
    func downloadFromSteam() {
        guard job == nil else { return }
        message = nil
        job = Job(title: "Downloading from Steam", detail: "Connecting to Steam…", fraction: nil)
        UIApplication.shared.isIdleTimerDisabled = true
        let staging = paths.root.appendingPathComponent("steam-download", isDirectory: true)
        let files = files, steam = steam
        EventLog.write("[steam] game download: start")
        downloadTask = Task { [weak self] in
            var failure: String?
            do {
                try GameFiles.checkRoomForSteamDownload(staging: staging)
                let c = try await steam.session()
                defer { c.close() }
                try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
                var backup = URLResourceValues()
                backup.isExcludedFromBackup = true
                var folder = staging
                try? folder.setResourceValues(backup)
                let d = SteamGameDownload(connection: c, destination: staging)
                d.include = GameFiles.steamWants
                var last = Date.distantPast
                try await d.run { p in
                    let now = Date()
                    guard now.timeIntervalSince(last) > 0.25 || p.phase == "Done" else { return }
                    last = now
                    Task { @MainActor [weak self] in
                        guard self?.job != nil else { return }
                        if p.total > 0 {
                            self?.job?.detail = String(format: "%.2f of %.2f GB", Double(p.done) / 1e9, Double(p.total) / 1e9)
                            self?.job?.fraction = Double(p.done) / Double(p.total)
                        } else {
                            self?.job?.detail = p.phase
                        }
                    }
                }
                self?.job = Job(title: "Putting the game files in place", detail: "", fraction: nil)
                try await Task.detached(priority: .userInitiated) { try files.adoptSteamDownload(from: staging) }.value
                EventLog.write("[steam] game download: done")
            } catch is CancellationError {
                failure = "Stopped. Download again to go on where it was."
            } catch {
                failure = Task.isCancelled ? "Stopped. Download again to go on where it was." : SteamAchievements.describe(error)
                EventLog.write("[steam] game download: \(SteamAchievements.describe(error))")
            }
            UIApplication.shared.isIdleTimerDisabled = false
            guard let self else { return }
            self.downloadTask = nil
            self.job = nil
            self.message = failure
            self.refresh()
        }
    }

    func removeFiles() {
        do { try files.remove() } catch { message = error.localizedDescription }
        refresh()
        route = .setup
    }

    /// Runs a job on the game files off the main actor, with its progress on the setup screen.
    func run(title: String, _ work: @escaping @Sendable (GameFiles, @escaping (String, Double) -> Void, @escaping () -> Bool) throws -> Void) {
        guard job == nil else { return }
        message = nil
        job = Job(title: title, detail: "", fraction: nil)
        let flag = CancelFlag()
        cancelFlag = flag
        let files = files
        Task.detached(priority: .userInitiated) {
            var failure: String?
            do {
                try work(files, { detail, fraction in
                    Task { @MainActor [weak self] in
                        guard self?.job != nil else { return }
                        self?.job?.detail = detail
                        self?.job?.fraction = fraction
                    }
                }, { flag.isSet })
            } catch is CancellationError {
                failure = "Stopped. Start it again to go on where it was."
            } catch {
                failure = error.localizedDescription
            }
            await MainActor.run {
                self.job = nil
                self.message = failure
                self.refresh()
            }
        }
    }

    func continueToLauncher() {
        guard canPlay else { return }
        confirmFiles()
        route = .home
    }

    /// The setup screen's Continue (or Done): the welcome screen the first time the game was built
    /// on this device, else the main menu. Someone who had FF7Recomp before (it was installed
    /// over theirs) goes straight on; What's New greets them there.
    func finishSetup() {
        #if FF7_ONDEVICE_BUILDER
        if canPlay && !UserDefaults.standard.bool(forKey: Self.confirmedKey) {
            welcomeAfterBuild = true
            return
        }
        #endif
        continueToLauncher()
    }

    /// The first launch of a Builder IPA, or the first Continue after building on this device:
    /// the welcome screen instead of the game files' status.
    var showsWelcome: Bool {
        (filesBuiltIn || welcomeAfterBuild) && canPlay && !UserDefaults.standard.bool(forKey: Self.confirmedKey)
    }

    /// The game files are confirmed: from now on the app opens on the main menu. The first time
    /// (a new install), this version's What's New counts as seen; the welcome said it all.
    private func confirmFiles() {
        if !UserDefaults.standard.bool(forKey: Self.confirmedKey) { WhatsNew.markSeen() }
        UserDefaults.standard.set(true, forKey: Self.confirmedKey)
        welcomeAfterBuild = false
    }

    /// Has the setup been confirmed (this install, or one it was installed over).
    nonisolated static var filesConfirmed: Bool { UserDefaults.standard.bool(forKey: confirmedKey) }

    func showSetup() {
        refresh()
        route = .setup
    }

    /// Play: the saves sync with Steam Cloud (when on; at most 20 s) and RetroAchievements' set
    /// is downloaded (when signed in; at most 20 s), FFNx's files from the app go into the game
    /// folder, then the play view opens.
    func play() {
        refresh()
        guard canPlay else { route = .setup; return }
        if Self.previewLauncher { continueToLauncher(); return }
        guard !syncingSaves else { return }
        if resumeChoice == nil {
            if ResumeState.enabled, let info = ResumeState.info(paths) { resumeOffer = info; return }
            ResumeState.discard(paths)   // none, or one this app can't use (from before an update)
            resumeChoice = false
        }
        if cloud.active || ra.signedIn {
            syncingSaves = true
            Task {
                async let saves: Void = SteamCloudSaves.atMost(20) {
                    if self.cloud.active { await self.cloud.sync(why: "play") }
                }
                async let set: Void = SteamCloudSaves.atMost(20) { await self.ra.prepare() }
                _ = await (saves, set)
                syncingSaves = false
                startGame()
            }
            return
        }
        startGame()
    }

    /// The launcher's answer to "Continue where you left off?": Continue picks up there, Start
    /// Normally deletes the state. Either way Play goes on.
    func answerResume(_ resume: Bool) {
        resumeOffer = nil
        resumeChoice = resume
        if !resume { ResumeState.discard(paths) }
        play()
    }

    private func startGame() {
        CloudSync.gameStarted.set()   // a sync still running from here on leaves the saves alone
        // the play view covers the logos, title and save it passes through on the way (ResumeCover)
        ResumeState.launching = resumeChoice == true ? ResumeState.info(paths).map { ($0, homeArt.image) } : nil
        ResumeState.prepareLaunch(paths, resume: resumeChoice == true)
        resumeChoice = nil
        UserFolders.prepare(paths: paths)
        files.installRuntime()
        files.setFrameRate(frameRate)
        files.setGameOptions()
        RetroArchShaders.shared.writeSettings()   // the preset's absolute path, for this install
        ModCacheRefresh.run(paths: paths)   // after an app or mod update, no stale cached mod files
        files.setAspect(aspect)
        files.setSteamAchievements(steam.active)
        AspectMode.playing = aspect
        confirmFiles()
        route = .home
        playing = true
    }

    /// Mods change the game's files as it loads them, so they open only once the game files
    /// are here and confirmed (the 1.02 US exe and its data).
    var modsUnlocked: Bool { hasFiles }
}

/// How fast the game runs: FFNx's `ff7_fps_limiter` (FFNx.toml), as FFNx's settings offer it.
/// The game's own rates are 30 FPS in the field and on the world map, 15 in battle, 60 in menus.
enum FrameRate: Int, CaseIterable, Identifiable {
    case original = 0
    case originalFixed = 1
    case battle30 = 2
    case all60 = 3
    /// 60 FPS with battles at 30 (FF7_BATTLE30), for when battles cannot hold 60.
    case all60Battle30 = 103
    /// The core's FFNx: field at 120, world map and battles at 60.
    case field120 = 4

    static let key = "ff7.frameRate"
    /// What FF7Recomp has run at so far.
    static let standard = FrameRate.originalFixed
    var id: Int { rawValue }
    /// FFNx's ff7_fps_limiter for this choice.
    var limiter: Int { self == .all60Battle30 ? FrameRate.all60.rawValue : rawValue }
    var label: String {
        switch self {
        case .all60Battle30: return "60 FPS, battles at 30"
        case .original: return "Original"
        case .originalFixed: return "Original, fixed"
        case .battle30: return "30 FPS battles"
        case .all60: return "60 FPS"
        case .field120: return "120 FPS (experimental)"
        }
    }
    var detail: String {
        switch self {
        case .original: return "As shipped: 30 FPS in the field, 15 in battle, 60 in menus, with the game's own timing bugs."
        case .originalFixed: return "As shipped, with FFNx's fixes for the game's timing bugs."
        case .battle30: return "Battles at 30 FPS instead of 15; the rest as shipped."
        case .all60: return "Everything at 60 FPS: smoother, uses more battery."
        case .all60Battle30: return "60 FPS in the field, on the world map and in minigames; battles at 30, for when battles slow down at 60."
        case .field120: return "Field at 120 FPS on a 120 Hz screen; world map and battles at 60. Uses the most battery."
        }
    }
}

/// The picture's shape: FFNx's `aspect_ratio`. 16:9 is FFNx's widescreen mode: battles,
/// the world map and wide field screens use the whole width, menus stay 4:3 in the middle; a field whose background is not wide
/// enough keeps side bars (a widescreen mod's backgrounds and config fill those in).
enum AspectMode: Int, CaseIterable, Identifiable {
    case original = 0
    case widescreen = 2

    static let key = "ff7.aspect"
    var id: Int { rawValue }
    /// The setting (16:9 unless the player chose 4:3).
    static var current: AspectMode {
        (UserDefaults.standard.object(forKey: key) as? Int).flatMap(AspectMode.init(rawValue:)) ?? .widescreen
    }
    /// What the running game was started with: FFNx reads aspect_ratio once, at boot, so the
    /// play view keeps to it even if the setting changes.
    static var playing: AspectMode = current

    /// Width over height of the game's picture.
    var ratio: CGFloat { self == .original ? 4.0 / 3.0 : 16.0 / 9.0 }
    var label: String { self == .original ? "4:3 (original)" : "16:9 widescreen" }
    var detail: String {
        switch self {
        case .original: return "The game as it was made, with bars at the sides."
        case .widescreen: return "Battles, the world map and wide field screens fill a 16:9 picture. Menus stay 4:3 in the middle, and field screens whose backgrounds are not wide enough keep narrow bars at the sides."
        }
    }
}

/// A flag one thread sets and another reads.
final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func set() { lock.lock(); value = true; lock.unlock() }
    func reset() { lock.lock(); value = false; lock.unlock() }
}

extension UTType {
    static var iroArchive: UTType {
        UTType(importedAs: "com.ff7recomp.iro", conformingTo: .data)
    }
}
