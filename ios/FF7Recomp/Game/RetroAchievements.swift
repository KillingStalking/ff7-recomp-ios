import CryptoKit
import Foundation
import Security

/// RetroAchievements online, Casual mode only (the core's 2.0.33/2.0.34, GitHub #128 there).
/// RetroAchievements lets recomps and decomps use an existing set (Dec 2026, forum topic 38675)
/// when they use the set as it is, never submit Hardcore unlocks, and send a User-Agent of their
/// own. So:
///  - the player signs in to their own RA account; only RA's token is kept (in the Keychain),
///    never the password,
///  - before each start the set of FINAL FANTASY VII (PlayStation) is downloaded as RA publishes
///    it, by its game id (no disc hash is claimed: this is not the disc),
///  - every request says "FF7Recomp/<version> (iOS ...) rcheevos/12.5.0", every unlock goes with h=0.
/// The set reads PS1 RAM; the core mirrors a few PS1 addresses (src/ffnx_port/achievements.cpp:
/// the savemap, the field, the music, the battle formation, "in a battle"). An achievement runs
/// here only when every address it reads is inside those (and it reads no pointers), so nothing
/// unlocks from memory the port doesn't fill in. The game appends unlocks to
/// achievements/ra-pending.txt; they're sent every 15 s while playing and before the next start.
@MainActor
final class RetroAchievements: ObservableObject {
    static let gameID = 11242          // Final Fantasy VII (PlayStation) on retroachievements.org
    static let consolePS1 = 12
    /// RA adds a notice "achievement" (101000001, 'Warning: Unknown Emulator') for clients it
    /// doesn't list; ids from here up are such notices.
    static let warningIDs: Int64 = 101_000_000
    static let rcheevos = "12.5.0"
    /// The PS1 RAM the core mirrors (achievements.cpp), [start, end).
    static let mirrors: [(Int64, Int64)] = [(0x9C6E4, 0x9C6E4 + 0x10F4), (0x9A05C, 0x9A05C + 2), (0x9A14E, 0x9A14E + 2),
                                            (0x62F54, 0x62F54 + 2), (0x62FF9, 0x62FF9 + 2)]

    enum Phase: Equatable { case idle, working(String) }

    @Published private(set) var user: String?
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var error: String?
    /// "109 of 207": how many of the set can unlock in this port, after the last download.
    @Published private(set) var summary: String?
    @Published private(set) var waiting = 0

    private let dir: URL
    private let worker = RAWorker()

    init(paths: AppPaths) {
        dir = paths.root.appendingPathComponent("achievements", isDirectory: true)
        user = Keychain.read()?.user
        summary = UserDefaults.standard.string(forKey: "ff7.ra.summary")
        refreshCounts()
    }

    var signedIn: Bool { user != nil }

    func refreshCounts() { waiting = RAFiles(dir: dir).waiting() }

    /// The achievements folder (the set, your unlocks), for the list in Settings.
    var files: RAFiles { RAFiles(dir: dir) }

    // MARK: account

    func signIn(user name: String, password: String) {
        phase = .working("Signing in…")
        error = nil
        Task {
            do {
                let r = try await worker.post("login2", ["u": name.trimmingCharacters(in: .whitespaces), "p": password])
                guard r["Success"] as? Bool == true else { throw RAError(Self.message(r, "RetroAchievements didn't accept the sign-in.")) }
                let account = (r["User"] as? String) ?? name.trimmingCharacters(in: .whitespaces)
                guard let token = r["Token"] as? String, !token.isEmpty else { throw RAError("RetroAchievements sent no token.") }
                // another account's waiting unlocks are put aside for it (and this one's come back)
                try? await worker.switchOwner(dir: dir, to: account, from: Keychain.read()?.user)
                Keychain.write(user: account, token: token)
                user = account
                phase = .idle
                await prepare()
            } catch {
                self.error = error.localizedDescription
                phase = .idle
            }
        }
    }

    func signOut() {
        Keychain.delete()
        user = nil
        summary = nil
        UserDefaults.standard.removeObject(forKey: "ff7.ra.summary")
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("ra-set.txt"))   // the game goes back to the local set
    }

    // MARK: before a start

    /// Downloads the set and your unlocks; writes the runnable part for the game
    /// (achievements/ra-set.txt) and all of it (ra-all.txt). Errors are shown, never fatal: the
    /// game then keeps the last set it had.
    func prepare() async {
        guard let account = Keychain.read() else {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent("ra-set.txt"))
            return
        }
        phase = .working("Getting the achievement set…")
        error = nil
        defer { phase = .idle; refreshCounts() }
        do {
            let s = try await worker.prepare(dir: dir, user: account.user, token: account.token)
            summary = s
            UserDefaults.standard.set(s, forKey: "ff7.ra.summary")
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: unlocks

    /// Sends the game's unlocks (ra-pending.txt), always as Casual. Quiet: a failure leaves them
    /// waiting for the next try.
    func sync() async {
        guard let account = Keychain.read() else { return }
        _ = try? await worker.sync(dir: dir, user: account.user, token: account.token)
        refreshCounts()
    }

    /// RetroAchievements stopped taking the kept sign-in (the token expired or was reset): the
    /// unlocks wait until the player signs in again.
    var signInExpired: Bool { files.signInExpired }

    nonisolated static func message(_ r: [String: Any], _ fallback: String) -> String {
        if let e = r["Error"] as? String, !e.isEmpty { return e }
        return fallback
    }
}

struct RAError: LocalizedError {
    let errorDescription: String?
    init(_ s: String) { errorDescription = s }
}

/// The network and file work, off the main actor; one request sequence at a time.
actor RAWorker {
    private static let userAgent: String = {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        return "FF7Recomp/\(v) (iOS \(ProcessInfo.processInfo.operatingSystemVersionString)) rcheevos/\(RetroAchievements.rcheevos)"
    }()

    func post(_ request: String, _ values: [String: String]) async throws -> [String: Any] {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        var body = "r=\(request)"
        for (k, v) in values.sorted(by: { $0.key < $1.key }) {
            body += "&\(k)=\(v.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")"
        }
        var req = URLRequest(url: URL(string: "https://retroachievements.org/dorequest.php")!, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data(body.utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard var obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            let text = String(decoding: data.prefix(120), as: UTF8.self)
            throw RAError("RetroAchievements answered \(code)\(text.isEmpty ? "" : ": " + text)")
        }
        obj["_http"] = code
        return obj
    }

    /// RetroAchievements refused the account, not the request: a token that expired or was reset.
    static func signInRefused(_ r: [String: Any]) -> Bool {
        if r["Success"] as? Bool == true { return false }
        let http = (r["Status"] as? Int) ?? (r["_http"] as? Int) ?? 0
        let text = "\((r["Error"] as? String) ?? "") \((r["Code"] as? String) ?? "")"
        return http == 401 || text.range(of: "credential|token|log ?in", options: [.regularExpression, .caseInsensitive]) != nil
    }

    private func expired(_ files: RAFiles) -> RAError {
        try? files.write("ra-expired.txt", "1\n")
        return RAError("RetroAchievements needs you to sign in again. Your unlocks are kept until then.")
    }

    /// The unlocks waiting here were earned by ra-owner.txt's account. Another account signing in
    /// must not get them: they're put aside in ra-waiting-NAME.txt and come back when their own
    /// account signs in again.
    func switchOwner(dir: URL, to name: String, from current: String?) throws {
        let files = RAFiles(dir: dir), fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let owner = current ?? files.lines("ra-owner.txt").first?.trimmingCharacters(in: .whitespaces)
        if let owner, !owner.isEmpty, owner.caseInsensitiveCompare(name) != .orderedSame {
            for f in ["ra-sending.txt", "ra-pending.txt"] {
                try files.append(Self.waitingFile(owner), files.lines(f))
                try? fm.removeItem(at: dir.appendingPathComponent(f))
            }
            try? fm.removeItem(at: dir.appendingPathComponent("ra-unlocks.txt"))   // the other account's; prepare() gets this one's
            let mine = Self.waitingFile(name)
            try files.append("ra-pending.txt", files.lines(mine))
            try? fm.removeItem(at: dir.appendingPathComponent(mine))
        }
        try files.write("ra-owner.txt", name + "\n")
        try? fm.removeItem(at: dir.appendingPathComponent("ra-expired.txt"))
    }

    private static func waitingFile(_ user: String) -> String {
        let safe = user.lowercased().map { $0.isLetter && $0.isASCII || $0.isNumber && $0.isASCII || $0 == "_" || $0 == "-" ? String($0) : "_" }.joined()
        return "ra-waiting-\(safe).txt"
    }

    func prepare(dir: URL, user: String, token: String) async throws -> String {
        let files = RAFiles(dir: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if files.lines("ra-owner.txt").isEmpty { try? files.write("ra-owner.txt", user + "\n") }   // signed in before owners were kept
        let game = String(RetroAchievements.gameID)
        let r = try await post("patch", ["u": user, "t": token, "g": game])
        if Self.signInRefused(r) { throw expired(files) }
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("ra-expired.txt"))   // the sign-in works
        _ = try? await sync(dir: dir, user: user, token: token)   // anything still waiting
        guard let p = r["PatchData"] as? [String: Any], (r["Success"] as? Bool) ?? true else {
            throw RAError(RetroAchievements.message(r, "Couldn't get the achievement set."))
        }
        let title = ((p["Title"] as? String) ?? "").trimmingCharacters(in: .whitespaces)
        guard (p["ConsoleID"] as? Int) == RetroAchievements.consolePS1, title.lowercased() == "final fantasy vii" else {
            throw RAError("RetroAchievements game \(game) is \"\(title)\", not FINAL FANTASY VII.")
        }
        var run = "1.0\nFinal Fantasy VII (RetroAchievements)\n", all = run
        var core = 0, active = 0
        for o in (p["Achievements"] as? [[String: Any]]) ?? [] {
            guard (o["Flags"] as? Int) == 3 else { continue }                       // core only (5 = unofficial)
            let id = (o["ID"] as? NSNumber)?.int64Value ?? 0
            guard id < RetroAchievements.warningIDs else { continue }               // RA's own notice, not FF7's
            core += 1
            let mem = (o["MemAddr"] as? String) ?? ""
            let ok = Self.runnable(mem)
            if ok { active += 1 }
            func q(_ k: String) -> String { RAFiles.quote((o[k] as? String) ?? "") }
            let line = "\(id):\(RAFiles.quote(mem)):\(q("Title")):\(q("Description"))::::\(q("Author")):\((o["Points"] as? Int) ?? 0):::::\(q("BadgeName"))\n"
            all += line
            if ok { run += line }
        }
        // your unlocks (Casual and Hardcore both count as done here)
        var done: [Int64] = []
        let s = try await post("startsession", ["u": user, "t": token, "g": game, "l": RetroAchievements.rcheevos])
        if Self.signInRefused(s) { throw expired(files) }
        guard (s["Success"] as? Bool) ?? (s["Unlocks"] != nil) else {   // keep the last known unlocks
            throw RAError(RetroAchievements.message(s, "Couldn't get your unlocks."))
        }
        for k in ["Unlocks", "HardcoreUnlocks"] {
            for u in (s[k] as? [[String: Any]]) ?? [] {
                let id = (u["ID"] as? NSNumber)?.int64Value ?? 0
                if id > 0, id < RetroAchievements.warningIDs, !done.contains(id) { done.append(id) }
            }
        }
        let local = files.unlockTimes()
        var un = done.map { "\($0)\t\(local[$0] ?? "1")\n" }.joined()
        for l in files.lines("ra-pending.txt") { un += l + "\n" }                    // not sent yet
        try files.write("ra-unlocks.txt", un)
        try files.write("ra-all.txt", all)
        try files.write("ra-set.txt", run)
        NSLog("[ra] set %@: %d achievements, %d can unlock in this port, %d already yours", game, core, active, done.count)
        return "\(active) of \(core)"
    }

    /// Sends ra-pending.txt ("id TAB unix time"), always as Casual (h=0). An unlock is dropped
    /// only when RA has it or refuses that achievement itself; with no connection, a busy server
    /// or an expired sign-in it waits.
    func sync(dir: URL, user: String, token: String) async throws -> [String] {
        let files = RAFiles(dir: dir)
        if files.signInExpired { return [] }
        let fm = FileManager.default
        let pending = dir.appendingPathComponent("ra-pending.txt"), sending = dir.appendingPathComponent("ra-sending.txt")
        // taken whole (a rename): the game's next unlock starts a new ra-pending.txt
        if !fm.fileExists(atPath: sending.path), fm.fileExists(atPath: pending.path) {
            do { try fm.moveItem(at: pending, to: sending) } catch { return [] }
        }
        let todo = files.lines("ra-sending.txt")
        if todo.isEmpty { try? fm.removeItem(at: sending); return [] }
        var sent: [String] = [], left: [String] = []
        var failed: Error?
        for line in todo {
            let id = line.split(separator: "\t").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            if id.isEmpty { continue }
            if failed != nil { left.append(line); continue }
            do {
                let r = try await post("awardachievement", ["u": user, "t": token, "a": id, "h": "0", "v": md5(id + user + "0")])
                let err = (r["Error"] as? String) ?? ""
                let http = (r["_http"] as? Int) ?? 0
                NSLog("[ra] unlock %@ (Casual): %@", id, r["Success"] as? Bool == true ? "sent" : err)
                if Self.signInRefused(r) {
                    failed = expired(files)
                    left.append(line)
                } else if http == 429 || http >= 500 {
                    failed = RAError("RetroAchievements is busy: \(err)")
                    left.append(line)
                } else {
                    sent.append(id)   // sent, already there, or that achievement refused: not retried forever
                }
            } catch {
                failed = error
                left.append(line)
            }
        }
        if !left.isEmpty {   // what couldn't be sent goes back, appended as the game does
            let text = left.joined(separator: "\n") + "\n"
            if let h = try? FileHandle(forWritingTo: pending) {
                h.seekToEndOfFile(); h.write(Data(text.utf8)); try? h.close()
            } else {
                try? Data(text.utf8).write(to: pending)
            }
        }
        try? fm.removeItem(at: sending)
        if let failed, sent.isEmpty { throw failed }
        return sent
    }

    /// True when every memory read is a fixed address inside the mirrored PS1 RAM. A read may
    /// carry a d (delta), p (prior), b (BCD) or ~ (inverted) prefix; AddAddress (I:) is a pointer.
    static func runnable(_ mem: String) -> Bool {
        if mem.isEmpty { return false }
        if mem.range(of: #"(^|[_S])I:"#, options: .regularExpression) != nil { return false }
        guard let re = try? NSRegularExpression(pattern: #"(?<![0-9A-Za-z])[dpb~]?(0x[ HXLUMNOPQRSTKWIJG]?|f[FBHIMX])([0-9a-fA-F]+)"#) else { return false }
        let ns = mem as NSString
        var any = false
        for m in re.matches(in: mem, range: NSRange(location: 0, length: ns.length)) {
            let k = ns.substring(with: m.range(at: 1))
            let size: Character = k.count > 2 ? Array(k)[2] : k.hasPrefix("f") ? "X" : " "
            let bytes: Int64 = "HMNOPQRSTLUK".contains(size) ? 1 : "WJ".contains(size) ? 3 : ("XG".contains(size) || k.hasPrefix("f")) ? 4 : 2
            guard let addr = Int64(ns.substring(with: m.range(at: 2)), radix: 16) else { return false }
            guard RetroAchievements.mirrors.contains(where: { addr >= $0.0 && addr + bytes <= $0.1 }) else { return false }
            any = true
        }
        return any
    }

    private func md5(_ s: String) -> String {
        Insecure.MD5.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// The achievements folder's text files (the core's RA local-achievements format).
struct RAFiles {
    let dir: URL

    func lines(_ name: String) -> [String] {
        guard let t = try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8) else { return [] }
        return t.split(separator: "\n").map { $0.replacingOccurrences(of: "\r", with: "") }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// RetroAchievements no longer takes the kept sign-in (RAWorker.signInRefused).
    var signInExpired: Bool { FileManager.default.fileExists(atPath: dir.appendingPathComponent("ra-expired.txt").path) }

    func append(_ name: String, _ add: [String]) throws {
        if add.isEmpty { return }
        let url = dir.appendingPathComponent(name)
        let text = Data((add.joined(separator: "\n") + "\n").utf8)
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(text); try h.close()
        } else {
            try text.write(to: url)
        }
    }

    func waiting() -> Int { lines("ra-pending.txt").count + lines("ra-sending.txt").count }

    func unlockTimes() -> [Int64: String] {
        var m: [Int64: String] = [:]
        for l in lines("ra-unlocks.txt") {
            let t = l.split(separator: "\t")
            if let id = Int64(t[0].trimmingCharacters(in: .whitespaces)) { m[id] = t.count > 1 ? t[1].trimmingCharacters(in: .whitespaces) : "1" }
        }
        return m
    }

    func write(_ name: String, _ s: String) throws {
        try Data(s.utf8).write(to: dir.appendingPathComponent(name), options: .atomic)
    }

    /// One achievement of ra-set.txt / ra-all.txt.
    struct Achievement: Identifiable, Hashable {
        let id: Int64
        let title: String
        let description: String
        let points: Int
        let badge: String
    }

    /// The achievements in a set file, in its order.
    func achievements(_ name: String) -> [Achievement] {
        lines(name).dropFirst(2).compactMap { line in
            let f = Self.fields(line)
            guard f.count >= 14, let id = Int64(f[0]) else { return nil }
            return Achievement(id: id, title: f[2], description: f[3], points: Int(f[8]) ?? 0, badge: f[13])
        }
    }

    /// Every achievement unlocked on this account, sent or still waiting.
    func unlocked() -> Set<Int64> {
        var ids = Set(unlockTimes().keys)
        for l in lines("ra-pending.txt") + lines("ra-sending.txt") {
            if let id = Int64(l.split(separator: "\t").first?.trimmingCharacters(in: .whitespaces) ?? "") { ids.insert(id) }
        }
        return ids
    }

    /// A line's colon-separated fields, quoted ones unescaped.
    static func fields(_ line: String) -> [String] {
        var out: [String] = [], cur = "", quoted = false, escaped = false
        for ch in line {
            if escaped { cur.append(ch); escaped = false; continue }
            if quoted {
                if ch == "\\" { escaped = true } else if ch == "\"" { quoted = false } else { cur.append(ch) }
                continue
            }
            if ch == "\"" { quoted = true } else if ch == ":" { out.append(cur); cur = "" } else { cur.append(ch) }
        }
        out.append(cur)
        return out
    }

    /// A field of RA's local-achievements format: quoted, with \" and \\ escaped.
    static func quote(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: "") + "\""
    }
}

/// The RA account (user name and token) in the Keychain, this device only.
private enum Keychain {
    static let service = "com.ff7recomp.retroachievements"

    static func read() -> (user: String, token: String)? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecReturnData as String: true, kSecReturnAttributes as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? [String: Any],
              let user = d[kSecAttrAccount as String] as? String, let data = d[kSecValueData as String] as? Data,
              let token = String(data: data, encoding: .utf8), !user.isEmpty, !token.isEmpty else { return nil }
        return (user, token)
    }

    static func write(user: String, token: String) {
        delete()
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: user, kSecValueData as String: Data(token.utf8),
                                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        SecItemAdd(q as CFDictionary, nil)
    }

    static func delete() {
        SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
    }
}
