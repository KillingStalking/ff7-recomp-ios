import Foundation

/// The engine's options that the launcher sets before Play (engine core 1.1). Each reaches the
/// game one of three ways, all read once when the game starts:
///   boosters.txt  beside the game folder (the core's boosters.cpp, hext.cpp): speed, battles,
///                 rewards, controls, rumble
///   FFNx.toml     in the game folder: lighting, volumes
///   lighting/config.toml  in the game folder: Advanced lighting's table, shadow detail
///   environment   FF7_BATTLE30 (FrameRate.all60Battle30)
enum GameOptions {
    enum Key {
        static let speedSteps = "ff7.speedSteps"
        static let startSpeed = "ff7.startSpeed"
        static let startNoBattles = "ff7.startNoBattles"
        static let startBattlePlus = "ff7.startBattlePlus"
        static let frameSkip = "ff7.frameSkip"
        static let catchUp = "ff7.catchUp"
        static let shadowDetail = "ff7.shadowDetail"
        static let expMult = "ff7.expMult"
        static let apMult = "ff7.apMult"
        static let gilMult = "ff7.gilMult"
        static let saveAnywhere = "ff7.saveAnywhere"
        static let alwaysRun = "ff7.alwaysRun"
        static let autofire = "ff7.autofire"
        static let rumble = "ff7.rumble"
        static let screenFilter = "ff7.screenFilter"
        /// Settings > Display > Sharpen: 0 off .. 10 (FFNx's sharpen, the post shaders)
        static let sharpen = "ff7.sharpen"
        static let hdr = "ff7.hdr"
        static let lighting = "ff7.lighting"
        static let lightingOffInBattle = "ff7.lightingOffInBattle"
        static let ownVolumes = "ff7.ownVolumes"
        static let musicVolume = "ff7.musicVolume"
        static let sfxVolume = "ff7.sfxVolume"
        static let stretch = "ff7.stretch"
        /// Landscape: the status panel beside the game (Android's Side by side); swapped: on the left.
        static let sideBySide = "ff7.sideBySide"
        static let swapSides = "ff7.swapSides"
        /// Landscape without Side by side: the battle menu rises from the bottom on each turn.
        static let battleTray = "ff7.battleTray"
        /// Landscape without Side by side: the side tray, swiped in from the left edge, or the right one.
        static let sideTray = "ff7.sideDrawer"      // its name up to 0.12
        static let sideTrayRight = "ff7.sideTrayRight"
        /// Landscape without Side by side: the enemies' names and HP over the battle, top left, with the battle tray up.
        static let battleHud = "ff7.battleHud"
        /// Enemy HP through the whole battle, not only while the battle tray is up.
        static let battleHudAlways = "ff7.battleHudAlways"
    }

    /// Registered defaults, so reads before the first change see them. On an iPad, Stretch to
    /// fill starts on: its screen is near 4:3, so a 16:9 picture would otherwise leave a band.
    /// Side by side's panel side in landscape, or nil when it's off.
    static func panelSide(sideBySide: Bool, swap: Bool) -> PlayLayout.PanelSide? {
        sideBySide ? (swap ? .left : .right) : nil
    }

    @MainActor static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            Key.speedSteps: 0, Key.startSpeed: 1.0, Key.frameSkip: true, Key.catchUp: true,
            Key.shadowDetail: 4096,
            Key.expMult: 1, Key.apMult: 1, Key.gilMult: 1, Key.rumble: 0,
            Key.musicVolume: 100, Key.sfxVolume: 100,
            Key.stretch: Device.name == "iPad",
        ])
    }

    private static var d: UserDefaults { .standard }

    /// boosters.txt, one `key=value` a line (the core's boosters.cpp read_defaults; hext.cpp for
    /// saveanywhere).
    static func boostersText() -> String {
        var l: [String] = []
        let speed = d.double(forKey: Key.startSpeed)
        if speed > 1 { l.append("speed=\(speed == 1.5 ? "1.5" : String(Int(speed)))") }
        l.append("speedsteps=\(d.integer(forKey: Key.speedSteps))")
        if d.bool(forKey: Key.startNoBattles) { l.append("encounters=off") }
        if d.bool(forKey: Key.startBattlePlus) { l.append("battle=on") }
        l.append("frameskip=\(d.bool(forKey: Key.frameSkip) ? "on" : "off")")
        l.append("catchup=\(d.bool(forKey: Key.catchUp) ? "on" : "off")")   // 1x: skip frames to keep speed (#124)
        for (k, key) in [("exp", Key.expMult), ("ap", Key.apMult), ("gil", Key.gilMult)] {
            let m = d.integer(forKey: key)
            if m > 1 { l.append("\(k)=\(m)") }
        }
        if d.bool(forKey: Key.saveAnywhere) { l.append("saveanywhere=on") }
        if d.bool(forKey: Key.alwaysRun) { l.append("alwaysrun=on") }
        if d.bool(forKey: Key.autofire) { l.append("autofire=on") }
        l.append("rumble=\(d.integer(forKey: Key.rumble))")
        return l.joined(separator: "\n") + "\n"
    }

    /// FFNx.toml keys: Advanced lighting (and off in battles), and the volumes (-1: the game's
    /// own Config settings; sound effects go up to 400%, loud peaks limited).
    static func ffnxValues() -> [String: String] {
        let lighting = d.bool(forKey: Key.lighting)
        let own = d.bool(forKey: Key.ownVolumes)
        return [
            "enable_lighting": lighting ? "true" : "false",
            "screen_filter": "\(ScreenFilter.applied.rawValue)",
            "sharpen": "\(sharpen)",
            // HDR highlights: a half-float drawable and the post shaders' highlight boost (the
            // core's FFNx-edr patch); FF7MetalView follows the engine into extended range
            "enable_edr": d.bool(forKey: Key.hdr) ? "true" : "false",
            "ff7r_lighting_off_in_battle": lighting && d.bool(forKey: Key.lightingOffInBattle) ? "true" : "false",
            "external_music_volume": own ? "\(d.integer(forKey: Key.musicVolume))" : "-1",
            "external_sfx_volume": own ? "\(d.integer(forKey: Key.sfxVolume))" : "-1",
        ]
    }

    /// Advanced lighting's shadow map size (FFNx.lighting.toml's shadowmap_resolution): 4096
    /// (High, FFNx's own), 2048 (Medium) or 1024 (Low), for less GPU work and heat.
    static var shadowDetail: Int {
        let v = d.integer(forKey: Key.shadowDetail)
        return [1024, 2048, 4096].contains(v) ? v : 4096
    }

    /// Settings > Display > Sharpen (0 off .. 10): contrast-adaptive sharpening in the post
    /// shaders; off while a RetroArch shader is on, which draws the whole picture itself.
    static var sharpen: Int {
        RetroArchShaders.presetChosen ? 0 : max(0, min(10, d.integer(forKey: Key.sharpen)))
    }

    /// 16:9 stretched to fill the screen's width and height (landscape).
    static var stretch: Bool { d.bool(forKey: Key.stretch) }
}

/// Settings > Display > Screen filter: FFNx's `screen_filter` (the post shaders, ffnx_edit_android.py
/// in the core). Written into FFNx.toml at Play, and set at once while the game runs.
enum ScreenFilter: Int, CaseIterable, Identifiable {
    case off = 0, crt = 1, scanlines = 2, lcd = 3

    var id: Int { rawValue }
    static var current: ScreenFilter {
        ScreenFilter(rawValue: UserDefaults.standard.integer(forKey: GameOptions.Key.screenFilter)) ?? .off
    }
    /// What the engine gets: off while a RetroArch shader is on, which draws over the filtered
    /// picture from the frame before it (RetroArchShaders); the choice is kept for later.
    static var applied: ScreenFilter { RetroArchShaders.presetChosen ? .off : current }
    var label: String {
        switch self {
        case .off: return "Off"
        case .crt: return "CRT"
        case .scanlines: return "Scanlines"
        case .lcd: return "LCD grid"
        }
    }
}
