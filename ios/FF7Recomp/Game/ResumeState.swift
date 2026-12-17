import Foundation
import UIKit

/// Pick up where you left off. iOS may close FF7Recomp while it is in the background, and
/// everything since the last save point went with it. As the app leaves the screen (Home, the
/// app switcher, locking the device) the game makes a save state in its own slot,
/// `savestates/resume.ff7s` (the core's ff7_savestate.c; the slot shows no on-screen notes).
/// The next time Play is tapped the launcher offers it: Continue starts the game through the
/// core's quickboot "resume" (it continues the first save, then loads the state in the field);
/// Start Normally deletes it. Quitting from the game's ✕ deletes it too: that is the player's
/// own choice to stop. After a crash it is still there, so it is offered then as well.
enum ResumeState {
    /// Settings › Pick up where you left off (on unless turned off).
    static let key = "ff7.resumeState"
    static var enabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }

    struct Info: Identifiable {
        var location: String
        var playSeconds: UInt32
        var savedAt: Date
        var id: Date { savedAt }

        var playTime: String { String(format: "%d:%02d", playSeconds / 3600, playSeconds / 60 % 60) }
    }

    static func file(_ paths: AppPaths) -> URL { paths.saveStates.appendingPathComponent("resume.ff7s") }
    /// The core's quickboot reads `<root>/quickboot.txt` (the game runs in `<root>/game`).
    static func quickboot(_ paths: AppPaths) -> URL { paths.root.appendingPathComponent("quickboot.txt") }

    /// The state's header (ss_header in the core's ff7_savestate.c): magic, version, header
    /// size, build, saved_at at 80, mode, raw size, label, location at 160 (48 bytes),
    /// play_seconds at 208. Nil when there is none, or it is from another state version or
    /// another build of the engine (an app update: it may not load), or it was taken before a
    /// game was going.
    static func info(_ paths: AppPaths) -> Info? {
        guard let h = try? FileHandle(forReadingFrom: file(paths)) else { return nil }
        defer { try? h.close() }
        guard let d = try? h.read(upToCount: 212), d.count == 212 else { return nil }
        let b = [UInt8](d)
        func u32(_ at: Int) -> UInt32 { (0..<4).reduce(0) { $0 | UInt32(b[at + $1]) << (8 * $1) } }
        func i64(_ at: Int) -> Int64 { Int64(bitPattern: (0..<8).reduce(0) { $0 | UInt64(b[at + $1]) << (8 * $1) }) }
        guard b[0..<8].elementsEqual([0x46, 0x46, 0x37, 0x52, 0x53, 0x53, 0x1A, 0x01]),   // "FF7RSS\x1a\x01"
              u32(8) == stateVersion, u32(12) >= 212 else { return nil }
        // made by this engine: one from before an update can stop the game when it loads
        let build = String(decoding: b[16..<80].prefix { $0 != 0 }, as: UTF8.self)
        guard !build.isEmpty, build == String(cString: ff7_ios_savestate_build()) else { return nil }
        let loc = b[160..<208].prefix { $0 != 0 }
        let info = Info(location: String(decoding: loc, as: UTF8.self), playSeconds: u32(208),
                        savedAt: Date(timeIntervalSince1970: TimeInterval(i64(80))))
        return info.playSeconds > 0 ? info : nil
    }

    /// SS_VERSION in the core's ff7_savestate.c: a state of another version does not load.
    static let stateVersion: UInt32 = 3

    /// Before the game starts: quickboot.txt says "resume resume" (the named state) to pick up
    /// where the player left off, and is removed otherwise, so a normal start stays normal.
    static func prepareLaunch(_ paths: AppPaths, resume: Bool) {
        let q = quickboot(paths)
        if resume {
            try? "resume resume\n".write(to: q, atomically: true, encoding: .utf8)
        } else {
            try? FileManager.default.removeItem(at: q)
        }
    }

    /// The state this launch picks up from, with the home screen's art, for the play view's
    /// cover (ResumeCover); nil on a normal start.
    @MainActor static var launching: (info: Info, art: UIImage?)?

    static func discard(_ paths: AppPaths) {
        try? FileManager.default.removeItem(at: file(paths))
    }
}
