import Foundation
import SwiftUI

/// Steam achievements for FINAL FANTASY VII (opt-in): the 2026 re-release (app 3837340) or the
/// 2013 release (app 39140), whichever the Steam account owns.
///
/// FFNx's own FF7 achievement code decides when one is earned. It talks to the core's
/// steam_android.cpp (the game's stand-in for Steam), through files in `<root>/steam`:
///   state.txt    written here: "appid <id>", then "ach <API name> <0|1> <display name>" for
///                every FF7 achievement and whether this account has it on Steam
///   pending.txt  appended by the game on each unlock: "<API name>\t<unix time>"
/// sync() sends what is waiting to Steam (ClientStoreUserStats2, as the Steam client does), reads
/// the stats back to confirm, and rewrites state.txt. Unlocks made offline wait in pending.txt.
/// FFNx turns its achievement code on only when state.txt is here (enable_steam_achievements,
/// written at Play), so nothing changes for a player who never signs in.
///
/// The phone has its own Steam sign-in (a QR code approved in the Steam mobile app; no password
/// is typed here), kept in the iOS Keychain. Ported from the Android app's SteamLink.java.
@MainActor
final class SteamAchievements: ObservableObject {
    static let appRerelease: UInt32 = 3837340, app2013: UInt32 = 39140

    enum Phase: Equatable {
        case idle
        case qr(String)            // the sign-in challenge (s.team/q/…): a QR code, or open it in Steam
        case working(String)
        case steamGuard(SteamGuard)   // the password was right: Steam Guard's step
    }

    /// What Steam Guard asks for after the user name and password.
    struct SteamGuard: Equatable {
        var approveInApp = false       // a sign-in request in the Steam app (this device's too)
        var appCode = false            // the code the Steam app shows (Steam Guard)
        var emailCode = false          // a code Steam emailed
        var emailLink = false          // a link Steam emailed
        var emailHint: String?
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var accountName: String?
    /// Achievements this account has on Steam, and the game's total (from state.txt).
    @Published private(set) var unlocked = 0
    @Published private(set) var total = 0
    /// Earned in the game but not on Steam yet.
    @Published private(set) var waiting = 0
    @Published private(set) var lastSent: [String] = []
    @Published var error: String?

    private let dir: URL
    private var state: URL { dir.appendingPathComponent("state.txt") }
    private var pending: URL { dir.appendingPathComponent("pending.txt") }
    private var sending: URL { dir.appendingPathComponent("pending.sending") }
    private let store = KeychainAccountStore(service: "FF7Recomp Steam sign-in")
    private static let appKey = "ff7.steam.appid"
    private var signInTask: Task<Void, Never>?
    /// The sign-in waiting for Steam Guard, and its connection (submitGuardCode).
    private var guardSession: SteamLogin.CredentialsSession?
    private var guardConnection: SteamConnection?
    private var syncing = false

    init(paths: AppPaths = .standard) {
        dir = paths.root.appendingPathComponent("steam", isDirectory: true)
        accountName = store.load()?.accountName
        refreshCounts()
    }

    var signedIn: Bool { accountName != nil }
    /// On for the game: signed in and the account's achievements are known.
    var active: Bool { signedIn && FileManager.default.fileExists(atPath: state.path) }

    func refreshCounts() {
        var got = 0, all = 0
        for line in Self.lines(state) where line.hasPrefix("ach ") {
            let f = line.split(separator: " ", maxSplits: 3)
            guard f.count >= 3 else { continue }
            all += 1
            if f[2] == "1" { got += 1 }
        }
        unlocked = got
        total = all
        waiting = Self.lines(pending).count + Self.lines(sending).count
    }

    // MARK: sign in and out

    func signIn() {
        guard signInTask == nil else { return }
        error = nil
        phase = .working("Connecting to Steam…")
        signInTask = Task {
            defer { signInTask = nil }
            do {
                var c = try await SteamConnection.connect()
                defer { c.close() }
                var s = try await SteamLogin.beginQR(c)
                phase = .qr(s.challengeURL)
                var account: SteamAccount?
                var drops = 0
                while account == nil {
                    try await Task.sleep(nanoseconds: UInt64(max(1, s.interval) * 1e9))
                    do {
                        switch try await SteamLogin.poll(c, &s) {
                        case .waiting(let url): if let url { phase = .qr(url) }
                        case .approved(let a): account = a
                        }
                        drops = 0
                    } catch let e as SteamConnection.Failure {
                        // iOS closes the connection while FF7Recomp is in the background (the
                        // player is in the Steam app approving it): the sign-in session lives on
                        // at Steam, so reconnect and keep asking about the same one.
                        if case .result = e { throw e }
                        drops += 1
                        guard drops <= 5 else { throw e }
                        EventLog.write("[steam] sign-in: \(e), reconnecting")
                        c.close()
                        c = try await SteamConnection.connect()
                    }
                }
                guard let account else { return }
                EventLog.write("[steam] sign-in approved")
                try await finishSignIn(c, account)
            } catch is CancellationError {
            } catch {
                self.error = Self.describe(error)
                EventLog.write("[steam] sign-in: \(Self.describe(error))")
            }
            phase = .idle
            refreshCounts()
        }
    }

    /// Signs in with the Steam account's user name and password, then Steam Guard: approving
    /// in the Steam app (on this device too) or typing a code. The password goes to Steam only,
    /// encrypted with Steam's key, and is not kept; the Keychain keeps Steam's sign-in token.
    func signIn(user: String, password: String) {
        guard signInTask == nil else { return }
        error = nil
        phase = .working("Signing in to Steam…")
        signInTask = Task {
            defer {
                signInTask = nil
                guardSession = nil
                guardConnection = nil
            }
            do {
                var c = try await SteamConnection.connect()
                defer { c.close() }
                let s = try await SteamLogin.beginCredentials(c, account: user, password: password)
                EventLog.write("[steam] sign-in: password accepted, Steam Guard \(s.guardTypes)")
                guardSession = s
                guardConnection = c
                if !s.guardTypes.contains(1) {
                    phase = .steamGuard(SteamGuard(approveInApp: s.guardTypes.contains(4),
                                                   appCode: s.guardTypes.contains(3),
                                                   emailCode: s.guardTypes.contains(2),
                                                   emailLink: s.guardTypes.contains(5),
                                                   emailHint: s.emailHint))
                }
                var poll = s.poll
                var account: SteamAccount?
                var drops = 0
                while account == nil {
                    try await Task.sleep(nanoseconds: UInt64(max(1, poll.interval) * 1e9))
                    do {
                        if case .approved(let a) = try await SteamLogin.poll(c, &poll) { account = a }
                        drops = 0
                    } catch let e as SteamConnection.Failure {
                        // as with the QR code: iOS drops the connection while the player is in
                        // the Steam app or their email; the sign-in lives on at Steam
                        if case .result = e { throw e }
                        drops += 1
                        guard drops <= 5 else { throw e }
                        c.close()
                        c = try await SteamConnection.connect()
                        guardConnection = c
                    }
                }
                guard let account else { return }
                EventLog.write("[steam] sign-in approved")
                try await finishSignIn(c, account)
            } catch is CancellationError {
            } catch SteamConnection.Failure.result(_, let r) where r == 5 || r == 18 {
                self.error = "Steam didn't accept that user name and password."
            } catch {
                self.error = Self.describe(error)
                EventLog.write("[steam] sign-in: \(Self.describe(error))")
            }
            phase = .idle
            refreshCounts()
        }
    }

    /// A Steam Guard code: from email when that is what Steam asked for, else from the Steam app.
    func submitGuardCode(_ code: String) {
        guard let c = guardConnection, let s = guardSession, case .steamGuard(let g) = phase else { return }
        let text = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !text.isEmpty else { return }
        error = nil
        let type: Int32 = g.appCode ? 3 : 2
        phase = .working("Checking the code…")
        Task {
            do {
                try await SteamLogin.submitGuardCode(c, s, code: text, type: type)
                if case .working = phase { phase = .working("Signing in to Steam…") }
            } catch {
                self.error = "Steam didn't accept that code. Check it and try again."
                EventLog.write("[steam] Steam Guard code: \(Self.describe(error))")
                if signInTask != nil, case .working = phase { phase = .steamGuard(g) }
            }
        }
    }

    /// Signs in with the code the Builder shows (Steam Cloud Sync and Achievements Login): the
    /// Builder's own Steam sign-in, so no second phone or password is needed.
    func signIn(builderCode code: String) {
        guard signInTask == nil else { return }
        error = nil
        let account: SteamAccount
        switch SteamHandoff.read(code) {
        case .account(let a): account = a
        case .expired:
            error = "That code has expired. In the Builder, choose New Code."
            return
        case .notOurs:
            error = "That isn't the Builder's sign-in code."
            return
        }
        phase = .working("Signing in to Steam…")
        signInTask = Task {
            defer { signInTask = nil }
            do {
                let c = try await SteamConnection.connect()
                defer { c.close() }
                EventLog.write("[steam] sign-in from the Builder's code")
                try await finishSignIn(c, account)
            } catch is CancellationError {
            } catch {
                self.error = Self.describe(error)
                EventLog.write("[steam] sign-in from the Builder: \(Self.describe(error))")
            }
            phase = .idle
            refreshCounts()
        }
    }

    private func finishSignIn(_ c: SteamConnection, _ account: SteamAccount) async throws {
        phase = .working("Signing in to Steam…")
        try await SteamLogin.logOn(c, account)
        if !store.save(account) {
            error = "Signed in, but the \(Device.name)'s Keychain didn't keep the sign-in: you'll sign in again next time FF7Recomp starts."
        }
        accountName = account.accountName
        phase = .working("Reading your FF7 achievements…")
        do {
            try await exchange(c)
        } catch {
            self.error = "Signed in, but your FF7 achievements couldn't be read yet (\(Self.describe(error))). Tap Sync now to try again."
            EventLog.write("[steam] first sync: \(Self.describe(error))")
        }
    }

    func cancelSignIn() {
        signInTask?.cancel()
        signInTask = nil
        phase = .idle
    }

    /// Forgets the sign-in and what Steam said; unlocks still waiting stay waiting.
    func signOut() {
        store.clear()
        UserDefaults.standard.removeObject(forKey: Self.appKey)
        try? FileManager.default.removeItem(at: state)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("details.txt"))
        accountName = nil
        lastSent = []
        error = nil
        refreshCounts()
    }

    // MARK: sync

    /// Sends what the game unlocked and refreshes state.txt. Quiet: an error only shows when
    /// `report` (Sync now); otherwise it is tried again later.
    func sync(report: Bool = false) {
        refreshCounts()
        guard let account = store.load(), !syncing, signInTask == nil else { return }
        // nothing waiting and the state is known: no need to reach Steam
        guard report || waiting > 0 || !FileManager.default.fileExists(atPath: state.path) else { return }
        syncing = true
        if report { error = nil; phase = .working("Syncing with Steam…") }
        Task {
            defer { syncing = false; if report { phase = .idle }; refreshCounts() }
            do {
                let c = try await SteamConnection.connect()
                defer { c.close() }
                do {
                    try await SteamLogin.logOn(c, account)
                } catch let e as SteamLogin.LogOnError where e.needsNewSignIn {
                    store.clear()               // what was earned stays waiting in pending.txt
                    UserDefaults.standard.removeObject(forKey: Self.appKey)
                    accountName = nil
                    throw e
                }
                try await exchange(c)
            } catch {
                let text = Self.describe(error)
                EventLog.write("[steam] sync: \(text)")
                if report || accountName == nil { self.error = text }
            }
        }
    }

    /// A signed-in connection for Steam Cloud saves (SteamCloudSaves); the caller closes it.
    func session() async throws -> SteamConnection {
        guard let account = store.load() else {
            throw Failure("Sign in to Steam first (Settings › Achievements).")
        }
        let c = try await SteamConnection.connect()
        do {
            try await SteamLogin.logOn(c, account)
        } catch let e as SteamLogin.LogOnError where e.needsNewSignIn {
            c.close()
            store.clear()
            UserDefaults.standard.removeObject(forKey: Self.appKey)
            accountName = nil
            throw e
        } catch {
            c.close()
            throw error
        }
        return c
    }

    // MARK: Steam

    private struct Ach {
        let stat: UInt32; let bit: UInt32; let name: String; let display: String
        var desc = "", icon = "", iconGray = "", hidden = false
    }

    private func exchange(_ c: SteamConnection) async throws {
        guard let me = c.steamID else { throw SteamConnection.Failure.timeout("the sign-in") }
        let app = try await ownedApp(c)
        var st = try await Self.userStats(c, app: app, me: me)
        if st.result != 1 {
            // Steam keeps a game's stats ready for a running game: say FF7 is running, as the
            // Steam client does, and ask again
            // (closing the connection afterwards ends it)
            try await Self.setPlaying(c, app: app)
            try await Task.sleep(nanoseconds: 2_000_000_000)
            st = try await Self.userStats(c, app: app, me: me)
        }
        guard st.result == 1 else {
            throw Failure("Steam didn't return your FF7 achievements (\(SteamConnection.resultName(st.result)))")
        }
        let schema = Self.parseSchema(st.schema)
        guard !schema.isEmpty else { throw Failure("Steam returned no FF7 achievement list") }
        var values = st.values

        // what the game unlocked: pending.txt, moved aside so the game can keep appending
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: pending.path) {
            if fm.fileExists(atPath: sending.path) {
                try Self.append(sending, Self.lines(pending))
                try fm.removeItem(at: pending)
            } else {
                try fm.moveItem(at: pending, to: sending)
            }
        }
        var names: [String] = []
        for line in Self.lines(sending) {
            let n = line.split(separator: "\t", maxSplits: 1).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? ""
            if !n.isEmpty, !names.contains(n) { names.append(n) }
        }

        var push: [UInt32: UInt32] = [:]
        var newly: [String] = []
        for n in names {
            guard let a = schema[n] else { EventLog.write("[steam] not an FF7 Steam achievement: \(n)"); continue }
            var v = values[a.stat] ?? 0
            if v >> a.bit & 1 != 0 { continue }            // already on Steam
            v |= 1 << a.bit
            values[a.stat] = v
            push[a.stat] = v
            newly.append(a.display)
        }
        if !push.isEmpty {
            var m = ProtoWriter()
            m.fixed64(1, UInt64(app))
            m.fixed64(2, me)
            m.fixed64(3, me)
            m.uint(4, st.crc)
            m.bool(5, false)
            for (stat, value) in push.sorted(by: { $0.key < $1.key }) {
                var s = ProtoWriter()
                s.uint(1, stat)
                s.uint(2, value)
                m.message(6, s)
            }
            try await c.send(SteamConnection.EMsg.clientStoreUserStats2, m)
            EventLog.write("[steam] sent \(newly.count) achievement(s) to Steam: \(newly.joined(separator: ", "))")
            // read back: Steam answers the store on its own time
            var back: [UInt32: UInt32]?
            for _ in 0..<5 {
                try await Task.sleep(nanoseconds: 1_500_000_000)
                let again = try await Self.userStats(c, app: app, me: me)
                guard again.result == 1 else { continue }
                if push.allSatisfy({ (again.values[$0.key] ?? 0) & $0.value == $0.value }) {
                    back = again.values
                    break
                }
            }
            guard let back else { throw Failure("Steam didn't take the achievement(s) yet; they'll be sent again") }
            values = back
        }
        EventLog.write("[steam] app \(app): \(schema.count) achievements in Steam's list, \(names.count) were waiting here")
        try writeState(app: app, schema: schema, values: values)
        try? fm.removeItem(at: sending)
        if !newly.isEmpty { lastSent = newly }
        refreshCounts()
    }

    /// Which FF7 this account owns (remembered): the re-release first, then the 2013 release.
    private func ownedApp(_ c: SteamConnection) async throws -> UInt32 {
        let known = UInt32(UserDefaults.standard.integer(forKey: Self.appKey))
        if known != 0 { return known }
        for app in [Self.appRerelease, Self.app2013] {
            guard try await Self.owns(c, app) else { continue }
            UserDefaults.standard.set(Int(app), forKey: Self.appKey)
            return app
        }
        throw Failure("This Steam account doesn't own FINAL FANTASY VII on Steam, so it has no FF7 achievements")
    }

    static func owns(_ c: SteamConnection, _ app: UInt32) async throws -> Bool {
        var m = ProtoWriter()
        m.uint(1, app)
        guard let p = try await c.request(SteamConnection.EMsg.clientGetAppOwnershipTicket, m,
                                          what: "who owns FF7").first else { return false }
        let r = try ProtoMessage(p.body)
        return (r.uint(1) ?? 2) == 1
    }

    /// Tells Steam this account is playing FF7, as the Steam client does.
    private static func setPlaying(_ c: SteamConnection, app: UInt32) async throws {
        var g = ProtoWriter()
        g.fixed64(2, UInt64(app))
        var m = ProtoWriter()
        m.message(1, g)
        try await c.send(SteamConnection.EMsg.clientGamesPlayedWithDataBlob, m)
    }

    private struct Stats { var result: Int32; var crc: UInt32; var schema: Data; var values: [UInt32: UInt32] }

    /// ClientGetUserStats as the Steam client sends it: no cached schema (version -1, crc 0).
    private static func userStats(_ c: SteamConnection, app: UInt32, me: UInt64) async throws -> Stats {
        var m = ProtoWriter()
        m.fixed64(1, UInt64(app))
        m.uint(2, UInt32(0))
        m.int32(3, -1)
        m.fixed64(4, me)
        guard let p = try await c.request(SteamConnection.EMsg.clientGetUserStats, m,
                                          what: "your FF7 achievements").first else {
            throw SteamConnection.Failure.timeout("your FF7 achievements")
        }
        let r = try ProtoMessage(p.body)
        var values: [UInt32: UInt32] = [:]
        for s in r.messages(5) {
            if let id = s.uint(1) { values[UInt32(truncatingIfNeeded: id)] = UInt32(truncatingIfNeeded: s.uint(2) ?? 0) }
        }
        return Stats(result: r.int32(2) ?? 2, crc: UInt32(truncatingIfNeeded: r.uint(3) ?? 0),
                     schema: r.data(4) ?? Data(), values: values)
    }

    /// The achievement bits of the stats schema: API name -> (stat id, bit, display name).
    private static func parseSchema(_ data: Data) -> [String: Ach] {
        var out: [String: Ach] = [:]
        guard let root = KeyValues.parseBinary(data), let stats = find(root, "stats", depth: 3) else { return out }
        for stat in stats.children {
            guard let bits = stat["bits"], let statID = UInt32(stat.key) else { continue }
            for b in bits.children {
                guard let bit = UInt32(b.key), bit < 32, let name = b["name"]?.value, !name.isEmpty else { continue }
                // a display field: plain, or per language (English preferred)
                func text(_ key: String) -> String {
                    guard let d = b["display"]?[key] else { return "" }
                    if let en = d["english"]?.value, !en.isEmpty { return en }
                    return d.value ?? ""
                }
                let display = text("name")
                out[name] = Ach(stat: statID, bit: bit, name: name, display: display.isEmpty ? name : display,
                                desc: text("desc"), icon: text("icon"), iconGray: text("icon_gray"),
                                hidden: text("hidden") == "1")
            }
        }
        return out
    }

    private static func find(_ kv: KeyValues, _ key: String, depth: Int) -> KeyValues? {
        if kv.key.caseInsensitiveCompare(key) == .orderedSame { return kv }
        guard depth > 0 else { return nil }
        for c in kv.children { if let f = find(c, key, depth: depth - 1) { return f } }
        return nil
    }

    private func writeState(app: UInt32, schema: [String: Ach], values: [UInt32: UInt32]) throws {
        var text = "appid \(app)\n"
        for a in schema.values.sorted(by: { ($0.stat, $0.bit) < ($1.stat, $1.bit) }) {
            let got = (values[a.stat] ?? 0) >> a.bit & 1
            let display = a.display.replacingOccurrences(of: "\n", with: " ")
            text += "ach \(a.name) \(got) \(display)\n"
        }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: state, options: .atomic)
        // for the list in Settings (the game reads only state.txt): name, description, icons, hidden
        var details = "appid \(app)\n"
        func clean(_ s: String) -> String { s.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ") }
        for a in schema.values.sorted(by: { ($0.stat, $0.bit) < ($1.stat, $1.bit) }) {
            details += [a.name, clean(a.desc), a.icon, a.iconGray, a.hidden ? "1" : "0"].joined(separator: "\t") + "\n"
        }
        try? Data(details.utf8).write(to: dir.appendingPathComponent("details.txt"), options: .atomic)
    }

    /// One FF7 Steam achievement, for the list in Settings.
    struct Item: Identifiable {
        var id: String { name }
        let name: String
        let title: String
        let desc: String
        let icon: URL?
        let hidden: Bool
        /// On Steam.
        let got: Bool
        /// Earned in the game, not on Steam yet.
        let waiting: Bool
    }

    /// The achievements as of the last sync, in Steam's order.
    func items() -> [Item] {
        var app = "", got: [(String, Bool, String)] = []
        for line in Self.lines(state) {
            if line.hasPrefix("appid ") { app = String(line.dropFirst(6)) }
            guard line.hasPrefix("ach ") else { continue }
            let f = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: false).map(String.init)
            guard f.count >= 3 else { continue }
            got.append((f[1], f[2] == "1", f.count > 3 ? f[3] : f[1]))
        }
        var details: [String: [String]] = [:]
        for line in Self.lines(dir.appendingPathComponent("details.txt")) where !line.hasPrefix("appid ") {
            let f = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            if let n = f.first { details[n] = f }
        }
        let waiting = Set((Self.lines(pending) + Self.lines(sending)).compactMap {
            $0.split(separator: "\t").first.map { $0.trimmingCharacters(in: .whitespaces) }
        })
        return got.map { name, has, title in
            let d = details[name] ?? []
            let hash = has ? (d.count > 2 ? d[2] : "") : (d.count > 3 ? d[3] : "")
            // the schema's icon is the file name ("<sha1>.jpg"); older schemas give the hash alone
            let file = hash.contains(".") ? hash : hash + ".jpg"
            let icon = hash.isEmpty || app.isEmpty ? nil
                : URL(string: "https://cdn.akamai.steamstatic.com/steamcommunity/public/images/apps/\(app)/\(file)")
            return Item(name: name, title: title, desc: d.count > 1 ? d[1] : "", icon: icon,
                        hidden: d.count > 4 && d[4] == "1", got: has, waiting: !has && waiting.contains(name))
        }
    }

    // MARK: files

    private static func lines(_ url: URL) -> [String] {
        guard let s = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return s.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static func append(_ url: URL, _ lines: [String]) throws {
        let add = Data(lines.map { $0 + "\n" }.joined().utf8)
        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            try h.seekToEnd()
            try h.write(contentsOf: add)
        } else {
            try add.write(to: url)
        }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ d: String) { description = d }
    }

    nonisolated static func describe(_ e: Error) -> String {
        switch e {
        case let e as Failure: return e.description
        case let e as SteamConnection.Failure: return e.description
        case let e as SteamLogin.LogOnError: return e.description
        case let e as ProtoError: return e.description
        default: return e.localizedDescription
        }
    }
}
