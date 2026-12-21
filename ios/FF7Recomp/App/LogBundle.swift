import Foundation
import UIKit

/// The player's way to send us what happened: the game's logs, the device and the mods, in one
/// zip for a GitHub issue (Settings > Share logs, or offered after a crash), and the text of a
/// report sent from the app (ReportView, GitHubReporter).
///
/// The logs also sit in the Files app's FF7Recomp folder (On My iPhone > FF7Recomp > Logs),
/// refreshed at every launch, after a build on the device and at every share:
///   engine.log, engine.prev.log   the engine's output, this session and the one before
///                                 (a crash report ends the session it happened in)
///   events.log                    leaving the app, calls, pause and resume, the audio session
///   FFNx.log                      FFNx's own log (game modes, graphics, music)
///   build.log, compile.err        building the game on the device, and the compiler's messages
///   loader.log                    which game library the app loaded, the last starts
///   info.txt                      app version, device, iOS, mods in load order
enum LogBundle {
    static let folderName = "Logs"
    static let issuesURL = URL(string: "https://github.com/eepykith/ff7-recomp-ios/issues")!

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (build \(b))"
    }

    /// The device's model identifier ("iPhone19,4"); the simulator reports the one it runs.
    static var deviceModel: String {
        if let sim = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return sim + " (simulator)" }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    static var systemVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "iOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    /// The previous session ended in a crash: its engine log carries the crash handler's report.
    static func lastSessionCrashed(paths: AppPaths = .standard) -> Bool {
        let prev = paths.root.appendingPathComponent("engine.prev.log")
        guard let h = try? FileHandle(forReadingFrom: prev) else { return false }
        defer { try? h.close() }
        // the report is at the end; the last 64 KB is plenty
        let size = (try? h.seekToEnd()) ?? 0
        try? h.seek(toOffset: size > 65536 ? size - 65536 : 0)
        let tail = String(decoding: (try? h.readToEnd()) ?? Data(), as: UTF8.self)
        return tail.contains("[ff7] FAULT") || tail.contains("FATAL:")
    }

    /// A short id of the crashed session (the first line of engine.prev.log, its start time), so
    /// the after-crash offer is made once per crash.
    static func crashID(paths: AppPaths = .standard) -> String? {
        let prev = paths.root.appendingPathComponent("engine.prev.log")
        guard let h = try? FileHandle(forReadingFrom: prev) else { return nil }
        defer { try? h.close() }
        let head = String(decoding: (try? h.read(upToCount: 200)) ?? Data(), as: UTF8.self)
        return head.split(separator: "\n").first.map(String.init)
    }

    /// Copies the logs into Files > FF7Recomp > Logs and writes info.txt. Returns the folder.
    @discardableResult
    static func refreshFolder(paths: AppPaths = .standard, documents: URL = AppPaths.documents) -> URL {
        let fm = FileManager.default
        let folder = documents.appendingPathComponent(folderName, isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let sources: [(URL, String)] = [
            (paths.root.appendingPathComponent("engine.log"), "engine.log"),
            (paths.root.appendingPathComponent("engine.prev.log"), "engine.prev.log"),
            (paths.root.appendingPathComponent("events.log"), "events.log"),
            (paths.game.appendingPathComponent("FFNx.log"), "FFNx.log"),
            // building the game on the device (FF7RecompOnDevice); missing elsewhere, then skipped
            (paths.root.appendingPathComponent("build/build.log"), "build.log"),
            (paths.root.appendingPathComponent("build/compile.err"), "compile.err"),
            (paths.root.appendingPathComponent("loader.log"), "loader.log"),
        ]
        for (src, name) in sources {
            let dst = folder.appendingPathComponent(name)
            try? fm.removeItem(at: dst)
            if fm.fileExists(atPath: src.path) { try? fm.copyItem(at: src, to: dst) }
        }
        try? Data(info(paths: paths).utf8).write(to: folder.appendingPathComponent("info.txt"), options: .atomic)
        return folder
    }

    /// What the logs can't say: the app, the device, the mods in load order.
    static func info(paths: AppPaths = .standard) -> String {
        var s = "FF7Recomp \(appVersion)\n"
        s += "Engine: \(EngineBridge.version()), game built \(builtBy)\n"
        #if FF7_ONDEVICE_BUILDER
        s += "Signed for: \(OnDeviceBuilder.signedFor)\n"
        #endif
        s += "Device: \(deviceModel), \(systemVersion)\n"
        s += "Written: \(ISO8601DateFormatter().string(from: Date()))\n"
        s += "Last session crashed: \(lastSessionCrashed(paths: paths) ? "yes" : "no")\n\n"
        let loaded = ModLibrary(paths: paths).load()
        s += "Mods (load order, the first wins), language \(loaded.language ?? "en"):\n"
        if loaded.mods.isEmpty { s += "  none\n" }
        for (i, m) in loaded.mods.enumerated() {
            var line = "  \(i + 1). [\(m.enabled ? "on" : "off")] \(m.displayName)"
            if let v = m.info?.version { line += " v\(v)" }
            line += " (\(m.fileName))"
            if !m.options.isEmpty { line += " options: " + m.options.map { "\($0.id)=\($0.value)" }.joined(separator: ", ") }
            s += line + "\n"
        }
        s += "\nSettings:\n" + settings().map { "  \($0.key) = \($0.value)" }.joined(separator: "\n") + "\n"
        return s
    }

    /// Where the game library came from: built in the app, or by FF7Recomp Builder on a computer.
    static var builtBy: String {
        #if FF7_ONDEVICE_BUILDER
        return "on this device"
        #else
        return "by FF7Recomp Builder"
        #endif
    }

    /// The player's settings (on/off, numbers, choices), sorted. Leaves out anything that names an
    /// account (Steam, RetroAchievements), positions and layouts, and the app's own bookkeeping.
    static func settings() -> [(key: String, value: String)] {
        let skip = ["ff7.ra.", "ff7.steam", "ff7.guide", "ff7.padInsets", "ff7.padLayout", "ff7.crashOffered",
                    "ff7.builderUpdate", "ff7.missablesSeen", "ff7.modCache", "ff7.gameFilesConfirmed"]
        let extra: Set = ["screenReflection", "reflectionStrength", "screenGlow"]
        var out: [(String, String)] = []
        for (k, v) in UserDefaults.standard.dictionaryRepresentation() {
            guard k.hasPrefix("ff7.") || extra.contains(k), !skip.contains(where: { k.hasPrefix($0) }) else { continue }
            let low = k.lowercased()
            if ["user", "account", "token", "name", "login", "password"].contains(where: low.contains) { continue }
            switch v {
            case let n as NSNumber: out.append((String(k.dropFirst(k.hasPrefix("ff7.") ? 4 : 0)), n.stringValue))
            case let t as String where t.count <= 40: out.append((String(k.dropFirst(k.hasPrefix("ff7.") ? 4 : 0)), t))
            default: continue
            }
        }
        return out.sorted { $0.0 < $1.0 }
    }

    // MARK: Reports (Report a problem)

    /// The end of a log file, at most `bytes`, starting at a whole line.
    static func tail(_ url: URL, bytes: Int) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        let size = (try? h.seekToEnd()) ?? 0
        guard size > 0 else { return nil }
        try? h.seek(toOffset: size > UInt64(bytes) ? size - UInt64(bytes) : 0)
        var text = String(decoding: (try? h.readToEnd()) ?? Data(), as: UTF8.self)
        if size > UInt64(bytes), let nl = text.firstIndex(of: "\n") { text = "…\n" + text[text.index(after: nl)...] }
        return scrub(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Takes the app's own folder (and, in the simulator, the Mac's home folder, which holds the
    /// Mac's user name) out of text that is posted publicly: "~" stands for the app's folder.
    /// Any app folder counts, not only this one: a log written before a reinstall or update names
    /// the folder iOS gave the app then, with its own install ID.
    static func scrub(_ text: String) -> String {
        var t = text.replacingOccurrences(of: "/private" + NSHomeDirectory(), with: "~")
            .replacingOccurrences(of: NSHomeDirectory(), with: "~")
        // a path from elsewhere: /var/mobile/Containers/Data/Application/<UUID> (device),
        // .../Devices/<UUID>/data/Containers/... (simulator), /Users/<name>/... (simulator, Mac)
        let rules = [
            ("(/private)?(/[^\\s\"']*)?/[Cc]ontainers/(Data/Application|Bundle/Application|Shared/AppGroup)/[0-9A-Fa-f-]{36}", "~"),
            ("/Users/[^/\\s]+/", "/Users/~/"),
        ]
        for (pattern, with) in rules {
            guard let r = try? NSRegularExpression(pattern: pattern) else { continue }
            t = r.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: with)
        }
        return t
    }

    /// The logs a report carries, newest-relevant first, each cut to fit GitHub's 65,536-character
    /// issue limit with room for the rest.
    static func reportLogs(paths: AppPaths = .standard) -> [(name: String, text: String)] {
        let crashed = lastSessionCrashed(paths: paths)
        let r = paths.root
        let files: [(String, URL, Int)] = [
            ("engine.prev.log" + (crashed ? " (the session that crashed)" : " (the session before)"),
             r.appendingPathComponent("engine.prev.log"), crashed ? 22_000 : 8_000),
            ("engine.log (this session)", r.appendingPathComponent("engine.log"), crashed ? 6_000 : 18_000),
            ("events.log", r.appendingPathComponent("events.log"), 4_000),
            ("FFNx.log", paths.game.appendingPathComponent("FFNx.log"), 7_000),
            ("build.log", r.appendingPathComponent("build/build.log"), 4_000),
            ("compile.err", r.appendingPathComponent("build/compile.err"), 3_000),
            ("loader.log", r.appendingPathComponent("loader.log"), 1_500),
        ]
        return files.compactMap { name, url, bytes in tail(url, bytes: bytes).map { (name, $0) } }
    }

    /// A title from the player's words, else from the crash, else the version and device.
    static func reportTitle(_ what: String, paths: AppPaths = .standard) -> String {
        let first = what.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
        if !first.isEmpty { return first.count > 80 ? String(first.prefix(77)) + "…" : first }
        let crashed = lastSessionCrashed(paths: paths) ? "Crash" : "Problem"
        return "\(crashed) in FF7Recomp \(appVersion) on \(deviceModel)"
    }

    /// The issue's text, laid out as the Problem report form (.github/ISSUE_TEMPLATE/bug_report.yml).
    static func reportBody(what: String, includeLogs: Bool, paths: AppPaths = .standard) -> String {
        let said = what.trimmingCharacters(in: .whitespacesAndNewlines)
        var b = "### What happened\n\n\(said.isEmpty ? "_Not described: see the logs._" : said)\n\n"
        b += "### FF7Recomp version\n\n\(appVersion)\n\n"
        b += "### Device and iOS version\n\n\(deviceModel), \(systemVersion)\n\n"
        b += "### Logs\n\n"
        guard includeLogs else { return b + "_Not included._\n\n<sub>Sent from FF7Recomp's Report a problem.</sub>\n" }
        b += details("info.txt (version, mods, settings)", scrub(info(paths: paths)))
        for log in reportLogs(paths: paths) { b += details(log.name, log.text) }
        b += "<sub>Sent from FF7Recomp's Report a problem.</sub>\n"
        return String(b.prefix(64_000))
    }

    private static func details(_ summary: String, _ text: String) -> String {
        let fence = text.contains("```") ? "~~~~" : "```"
        return "<details><summary>\(summary)</summary>\n\n\(fence)\n\(text)\n\(fence)\n\n</details>\n\n"
    }

    /// GitHub's Problem report form in Safari, filled in: for players who don't sign in. A link
    /// carries about 8 KB, so the logs are info.txt and the end of the crash's log.
    static func prefilledReportURL(what: String, paths: AppPaths = .standard) -> URL {
        var logs = "info.txt:\n" + scrub(info(paths: paths))
        let log = lastSessionCrashed(paths: paths) ? "engine.prev.log" : "engine.log"
        if let t = tail(paths.root.appendingPathComponent(log), bytes: 2_500) { logs += "\n\(log), the end:\n" + t }
        let mods = info(paths: paths).components(separatedBy: "Mods (").dropFirst().first
            .flatMap { $0.components(separatedBy: "\n\nSettings:").first }.map { "Mods (" + $0 } ?? ""
        func url(_ logs: String) -> URL {
            var c = URLComponents(url: issuesURL.appendingPathComponent("new"), resolvingAgainstBaseURL: false)!
            c.queryItems = [
                URLQueryItem(name: "template", value: "bug_report.yml"),
                URLQueryItem(name: "labels", value: "bug"),
                URLQueryItem(name: "title", value: what.isEmpty ? "" : reportTitle(what, paths: paths)),
                URLQueryItem(name: "what", value: what),
                URLQueryItem(name: "app", value: appVersion),
                URLQueryItem(name: "device", value: "\(deviceModel), \(systemVersion)"),
                URLQueryItem(name: "mods", value: mods),
                URLQueryItem(name: "logs", value: "```\n" + logs + "\n```"),
            ]
            return c.url!
        }
        // trim the logs until the whole link fits
        var cut = logs
        while url(cut).absoluteString.count > 7_800, cut.count > 500 { cut = String(cut.prefix(cut.count * 3 / 4)) + "\n…" }
        return url(cut)
    }

    /// The Logs folder zipped (FF7Recomp-logs-<date>.zip in the temporary folder), for sharing.
    static func makeZip(paths: AppPaths = .standard) throws -> URL {
        let folder = refreshFolder(paths: paths)
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd-HHmm"
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("FF7Recomp-logs-\(stamp.string(from: Date())).zip")
        try? FileManager.default.removeItem(at: out)
        // reading a folder "for uploading" hands back a zip of it (the system's own zipper)
        var coordinatorError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordinatorError) { zip in
            do { try FileManager.default.copyItem(at: zip, to: out) } catch { copyError = error }
        }
        if let e = coordinatorError ?? copyError as NSError? { throw e }
        return out
    }
}
