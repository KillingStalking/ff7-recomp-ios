import Foundation
import Security
#if os(iOS)
import UIKit
#endif

/// The player's Steam sign-in: a QR code approved in the Steam mobile app, as SteamKit2's
/// QrAuthSession does, or the account's user name and password with Steam Guard
/// (beginCredentials). Steam answers with a refresh token, kept in the
/// Keychain; logons after that use it. Shared by the Builder (the Steam download) and the iOS app
/// (Steam achievements), each with its own sign-in.
struct SteamAccount: Codable, Equatable {
    var accountName: String
    var refreshToken: String
}

enum SteamLogin {
    /// k_EAuthTokenPlatformType_SteamClient: its refresh token logs a client on.
    private static let platformSteamClient: UInt64 = 1
    #if os(iOS)
    /// EOSType IOSUnknown.
    private static let osType: Int32 = -600
    /// Our own logon id, so the player's other Steam sessions (a PC, a Steam Deck, the Builder)
    /// stay signed in.
    private static let loginID: UInt32 = 0x0F7F_105E
    /// "FF7Recomp on iPhone" (the model, not the device's name: that is often the owner's name)
    static var deviceName: String { "FF7Recomp on " + UIDevice.current.model }
    #else
    /// EOSType MacOS14 (the Builder's oldest macOS).
    private static let osType: Int32 = -73
    /// Our own logon id, so a Steam client running on this Mac stays signed in.
    private static let loginID: UInt32 = 0x0F7F_B11D

    static var deviceName: String {
        "FF7Recomp Builder on " + (Host.current().localizedName ?? "a Mac")
    }
    #endif

    struct QRSession {
        var clientID: UInt64
        let requestID: Data
        let interval: Double
        var challengeURL: String
    }

    static func beginQR(_ c: SteamConnection) async throws -> QRSession {
        var details = ProtoWriter()
        details.string(1, deviceName)
        details.uint(2, platformSteamClient)
        details.int32(3, osType)
        var req = ProtoWriter()
        req.string(1, deviceName)
        req.uint(2, platformSteamClient)
        req.message(3, details)
        req.string(4, "Client")
        let r = try await c.service("Authentication.BeginAuthSessionViaQR#1", req, authed: false)
        guard let id = r.uint(1), let url = r.string(2), let request = r.data(3) else {
            throw SteamConnection.Failure.timeout("the sign-in code")
        }
        return QRSession(clientID: id, requestID: request, interval: Double(r.float(4) ?? 5), challengeURL: url)
    }

    enum PollResult {
        case waiting(newChallengeURL: String?)
        case approved(SteamAccount)
    }

    static func poll(_ c: SteamConnection, _ s: inout QRSession) async throws -> PollResult {
        var req = ProtoWriter()
        req.uint(1, s.clientID)
        req.bytes(2, s.requestID)
        let r = try await c.service("Authentication.PollAuthSessionStatus#1", req, authed: false)
        if let newID = r.uint(1), newID != 0 { s.clientID = newID }
        let newURL = r.string(2).flatMap { $0.isEmpty ? nil : $0 }
        if let newURL { s.challengeURL = newURL }
        if let token = r.string(3), !token.isEmpty, let name = r.string(6) {
            return .approved(SteamAccount(accountName: name, refreshToken: token))
        }
        return .waiting(newChallengeURL: newURL)
    }

    // MARK: user name and password

    /// A sign-in begun with the account's user name and password (as the Steam client and
    /// SteamKit2's CredentialsAuthSession do): the password goes to Steam only, encrypted with
    /// Steam's own RSA key, and is never kept. Then Steam Guard, as the account has it set up.
    struct CredentialsSession {
        var poll: QRSession            // the same polling as the QR sign-in (no challenge URL)
        let steamID: UInt64
        /// Steam Guard: what Steam accepts (EAuthSessionGuardType): 1 nothing more, 2 a code
        /// from email, 3 a code from the Steam app, 4 approving in the Steam app, 5 a link in email.
        let guardTypes: [Int32]
        /// The email domain Steam sent the code to (guard type 2's message), if any.
        let emailHint: String?
    }

    static func beginCredentials(_ c: SteamConnection, account: String, password: String) async throws -> CredentialsSession {
        var k = ProtoWriter()
        k.string(1, account)
        let key = try await c.service("Authentication.GetPasswordRSAPublicKey#1", k, authed: false)
        guard let mod = key.string(1), let exp = key.string(2), let stamp = key.uint(3) else {
            throw SteamConnection.Failure.timeout("Steam's sign-in key")
        }
        let encrypted = try rsaEncrypt(Data(password.utf8), modulusHex: mod, exponentHex: exp)
        var details = ProtoWriter()
        details.string(1, deviceName)
        details.uint(2, platformSteamClient)
        details.int32(3, osType)
        var req = ProtoWriter()
        req.string(1, deviceName)
        req.string(2, account)
        req.string(3, encrypted.base64EncodedString())
        req.uint(4, stamp)
        req.bool(5, true)                    // remember_login
        req.uint(6, platformSteamClient)
        req.uint(7, UInt64(1))               // k_ESessionPersistence_Persistent
        req.string(8, "Client")
        req.message(9, details)
        let r = try await c.service("Authentication.BeginAuthSessionViaCredentials#1", req, authed: false)
        guard let id = r.uint(1), let request = r.data(2) else {
            throw SteamConnection.Failure.timeout("the sign-in")
        }
        let allowed = r.messages(4)
        return CredentialsSession(
            poll: QRSession(clientID: id, requestID: request, interval: Double(r.float(3) ?? 5), challengeURL: ""),
            steamID: r.uint(5) ?? 0,
            guardTypes: allowed.compactMap { $0.int32(1) },
            emailHint: allowed.first(where: { $0.int32(1) == 2 })?.string(2))
    }

    /// A Steam Guard code typed by the player: 2 from email, 3 from the Steam app.
    static func submitGuardCode(_ c: SteamConnection, _ s: CredentialsSession, code: String, type: Int32) async throws {
        var req = ProtoWriter()
        req.uint(1, s.poll.clientID)
        req.fixed64(2, s.steamID)
        req.string(3, code)
        req.int32(4, type)
        _ = try await c.service("Authentication.UpdateAuthSessionWithSteamGuardCode#1", req, authed: false)
    }

    /// RSA PKCS#1 v1.5 with Steam's key (hex modulus and exponent).
    private static func rsaEncrypt(_ data: Data, modulusHex: String, exponentHex: String) throws -> Data {
        func bytes(_ hex: String) -> [UInt8] {
            var out: [UInt8] = [], chars = Array(hex.utf8)
            if chars.count % 2 == 1 { chars.insert(UInt8(ascii: "0"), at: 0) }
            var i = 0
            while i + 1 < chars.count {
                out.append(UInt8(String(decoding: chars[i...i + 1], as: UTF8.self), radix: 16) ?? 0)
                i += 2
            }
            return out
        }
        func der(_ tag: UInt8, _ body: [UInt8]) -> [UInt8] {
            var len: [UInt8]
            if body.count < 0x80 { len = [UInt8(body.count)] } else {
                var n = body.count, b: [UInt8] = []
                while n > 0 { b.insert(UInt8(n & 0xFF), at: 0); n >>= 8 }
                len = [0x80 | UInt8(b.count)] + b
            }
            return [tag] + len + body
        }
        func integer(_ b: [UInt8]) -> [UInt8] {
            var v = Array(b.drop(while: { $0 == 0 }))
            if v.isEmpty || v[0] & 0x80 != 0 { v.insert(0, at: 0) }
            return der(0x02, v)
        }
        let pkcs1 = der(0x30, integer(bytes(modulusHex)) + integer(bytes(exponentHex)))
        let attrs: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic]
        var err: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(Data(pkcs1) as CFData, attrs as CFDictionary, &err),
              let out = SecKeyCreateEncryptedData(key, .rsaEncryptionPKCS1, data as CFData, &err) else {
            throw SteamConnection.Failure.timeout("encrypting the password with Steam's key")
        }
        return out as Data
    }

    enum LogOnError: Error, CustomStringConvertible {
        case refused(Int32)
        var needsNewSignIn: Bool {
            if case .refused(let r) = self { return [5, 15, 27, 18, 63, 65, 85, 88].contains(r) }
            return false
        }
        var description: String {
            switch self {
            case .refused(let r): return "Steam refused the sign-in (\(SteamConnection.resultName(r)))"
            }
        }
    }

    /// Logs the connection on as the account (CMsgClientLogon with the refresh token as its
    /// access token), then keeps it alive.
    static func logOn(_ c: SteamConnection, _ account: SteamAccount) async throws {
        var ip = ProtoWriter()
        ip.fixed32(1, loginID)
        var b = ProtoWriter()
        b.uint(1, SteamConnection.protocolVersion)
        b.uint(2, loginID)
        b.uint(3, UInt32(0))
        b.uint(5, UInt32(1771))
        b.string(6, "english")
        b.uint(7, UInt32(bitPattern: osType))
        b.bool(8, true)
        b.message(11, ip)
        b.bytes(30, machineID())
        b.string(50, account.accountName)
        b.string(96, deviceName)
        b.bool(102, true)
        b.string(108, account.refreshToken)
        // the individual account "0" in the public universe, desktop instance, until Steam
        // answers with the real one
        try await c.send(SteamConnection.EMsg.clientLogon, b, steamID: 0x0110_0001_0000_0000)
        let p = try await c.next(SteamConnection.EMsg.clientLogOnResponse, what: "the sign-in")
        let r = try ProtoMessage(p.body)
        let result = r.int32(1) ?? 2
        guard result == 1 else { throw LogOnError.refused(result) }
        c.steamID = p.header.uint(1)
        c.sessionID = p.header.int32(2) ?? 0
        c.cellID = UInt32(r.uint(7) ?? 0)
        c.startHeartbeat(seconds: Int(r.int32(3) ?? 9))
    }

    /// The machine id Steam clients send at logon: a binary KeyValues "MessageObject" with three
    /// hashes. This Mac's are made once and kept.
    private static func machineID() -> Data {
        let key = "steamMachineSeed"
        let seed = UserDefaults.standard.string(forKey: key) ?? {
            let s = UUID().uuidString
            UserDefaults.standard.set(s, forKey: key)
            return s
        }()
        func hex(_ s: String) -> String {
            SteamCodec.sha1(Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
        }
        var d = Data([0x00]) + Data("MessageObject".utf8) + Data([0])
        for (name, salt) in [("BB3", "bb3"), ("FF2", "ff2"), ("3B3", "3b3")] {
            d += Data([0x01]) + Data(name.utf8) + Data([0]) + Data(hex(seed + salt).utf8) + Data([0])
        }
        d += Data([0x08, 0x08])
        return d
    }
}

/// Where the sign-in is kept: the Keychain (the Builder), or a file (development).
protocol SteamAccountStore {
    func load() -> SteamAccount?
    /// false when the sign-in could not be kept (it still works until the Builder quits)
    @discardableResult func save(_ a: SteamAccount) -> Bool
    func clear()
}

struct KeychainAccountStore: SteamAccountStore {
    var service = "FF7Recomp Builder Steam sign-in"
    private let account = "steam"

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func load() -> SteamAccount? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return try? JSONDecoder().decode(SteamAccount.self, from: d)
    }

    /// The saved sign-in's account name, from the item's label ("... Steam sign-in (name)"). On the
    /// Mac, load() can make macOS ask for permission and waits for the answer; this never asks.
    /// nil: no sign-in is saved.
    func savedName() -> String? {
        var q = query
        q[kSecReturnAttributes as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        let label = (out as? [String: Any])?[kSecAttrLabel as String] as? String ?? ""
        guard label.hasSuffix(")"), let open = label.range(of: " (", options: .backwards),
              open.upperBound < label.index(before: label.endIndex) else { return "your account" }
        return String(label[open.upperBound..<label.index(before: label.endIndex)])
    }

    @discardableResult func save(_ a: SteamAccount) -> Bool {
        guard let d = try? JSONEncoder().encode(a) else { return false }
        SecItemDelete(query as CFDictionary)
        var q = query
        q[kSecValueData as String] = d
        q[kSecAttrLabel as String] = "\(service) (\(a.accountName))"
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    func clear() { SecItemDelete(query as CFDictionary) }
}

struct FileAccountStore: SteamAccountStore {
    let url: URL
    func load() -> SteamAccount? { (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(SteamAccount.self, from: $0) } }
    @discardableResult func save(_ a: SteamAccount) -> Bool {
        guard (try? JSONEncoder().encode(a).write(to: url, options: .atomic)) != nil else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return true
    }
    func clear() { try? FileManager.default.removeItem(at: url) }
}
