import Foundation
import Security
import UIKit

/// Posts a problem report to FF7Recomp's GitHub issues as the player, after a one-time GitHub
/// sign-in in the app (device flow: the app shows a code, the player approves it on github.com).
///
/// The sign-in is a GitHub App ("FF7Recomp Reports") that may only read and write issues, and is
/// installed on eepykith/ff7-recomp-ios alone: its token can open an issue there and nothing else.
/// Its user tokens don't expire, so there is no refresh (and no client secret in the app).
/// With no client ID yet, `available` is false and the report opens GitHub's form instead.
@MainActor
final class GitHubReporter: ObservableObject {
    static let shared = GitHubReporter()

    /// The GitHub App's client ID (public; device flow needs no secret). Empty: not set up yet.
    static let clientID = "Iv23liRwsdrKUcpe3Zvh"
    static let repo = "eepykith/ff7-recomp-ios"

    enum State: Equatable {
        case signedOut
        /// Waiting for the player to enter `code` at `url`.
        case waiting(code: String, url: URL)
        case signedIn(login: String)
    }

    @Published private(set) var state: State = .signedOut
    @Published var error: String?
    /// GitHub's page in the in-app browser card (InAppBrowser); nil when it's closed.
    @Published var browser: URL?
    private var pollTask: Task<Void, Never>?

    var available: Bool { !Self.clientID.isEmpty }
    var login: String? { if case .signedIn(let l) = state { return l } else { return nil } }

    private init() {
        if let saved = Keychain.read() { state = .signedIn(login: saved.login) }
    }

    // MARK: Sign-in (device flow)

    /// Asks GitHub for a code, copies it and opens github.com/login/device; then waits for the
    /// player to approve it. `onSignedIn` runs once the token is saved.
    func signIn(onSignedIn: (() -> Void)? = nil) {
        guard available else { return }
        error = nil
        pollTask?.cancel()
        pollTask = Task {
            do {
                let start = try await Self.form("https://github.com/login/device/code", ["client_id": Self.clientID])
                guard let device = start["device_code"] as? String, let code = start["user_code"] as? String,
                      let uri = (start["verification_uri"] as? String).flatMap(URL.init(string:)) else {
                    throw Failure("GitHub didn't send a sign-in code.")
                }
                var interval = (start["interval"] as? Int) ?? 5
                let expires = Date().addingTimeInterval(Double((start["expires_in"] as? Int) ?? 900))
                state = .waiting(code: code, url: uri)
                openVerification()
                while !Task.isCancelled, Date() < expires {
                    try await Task.sleep(for: .seconds(interval))
                    let r = try await Self.form("https://github.com/login/oauth/access_token", [
                        "client_id": Self.clientID, "device_code": device,
                        "grant_type": "urn:ietf:params:oauth:grant-type:device_code",
                    ])
                    if let token = r["access_token"] as? String {
                        let user = try await Self.api("GET", "/user", token: token)
                        let login = (user["login"] as? String) ?? "GitHub"
                        Keychain.write(login: login, token: token)
                        state = .signedIn(login: login)
                        browser = nil
                        onSignedIn?()
                        return
                    }
                    switch r["error"] as? String {
                    case "authorization_pending": continue
                    case "slow_down": interval += 5
                    case "access_denied": throw Failure("The sign-in was cancelled on GitHub.")
                    case "expired_token": throw Failure("The code ran out. Try again.")
                    default: throw Failure((r["error_description"] as? String) ?? "GitHub didn't accept the sign-in.")
                    }
                }
                if !Task.isCancelled { throw Failure("The code ran out. Try again.") }
            } catch is CancellationError {
            } catch {
                self.error = error.localizedDescription
                browser = nil
                if case .waiting = state { state = .signedOut }
            }
        }
    }

    /// Copies the code and opens GitHub's page to enter it in a card over the app (again, if the
    /// player closed it). Not Safari: FF7Recomp would go to the background and lose its network.
    func openVerification() {
        guard case .waiting(let code, let url) = state else { return }
        UIPasteboard.general.string = code
        browser = url
    }

    func cancelSignIn() {
        pollTask?.cancel()
        browser = nil
        if case .waiting = state { state = .signedOut }
    }

    func signOut() {
        cancelSignIn()
        Keychain.delete()
        state = .signedOut
    }

    // MARK: Posting

    /// Opens an issue; returns its page. A token GitHub no longer accepts signs out.
    func post(title: String, body: String) async throws -> URL {
        guard let token = Keychain.read()?.token else { throw Failure("Sign in to GitHub first.") }
        do {
            let issue = try await Self.api("POST", "/repos/\(Self.repo)/issues", token: token,
                                           json: ["title": title, "body": body, "labels": ["bug"]])
            guard let page = (issue["html_url"] as? String).flatMap(URL.init(string:)) else {
                throw Failure("GitHub didn't say where the report went.")
            }
            return page
        } catch let f as Failure where f.status == 401 {
            signOut()
            throw Failure("GitHub signed you out. Sign in again to send the report.")
        }
    }

    // MARK: HTTP

    struct Failure: LocalizedError {
        var message: String
        var status = 0
        init(_ message: String, status: Int = 0) { self.message = message; self.status = status }
        var errorDescription: String? { message }
    }

    private static func form(_ url: String, _ fields: [String: String]) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: url)!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents()
        c.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        req.httpBody = Data((c.percentEncodedQuery ?? "").utf8)
        let (data, _) = try await URLSession.shared.data(for: req)
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private static func api(_ method: String, _ path: String, token: String, json: [String: Any]? = nil) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: "https://api.github.com" + path)!)
        req.httpMethod = method
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        req.setValue("FF7Recomp-iOS", forHTTPHeaderField: "User-Agent")
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(status) else {
            throw Failure((obj["message"] as? String).map { "GitHub: \($0)" } ?? "GitHub answered \(status).", status: status)
        }
        return obj
    }

    /// The GitHub sign-in, kept in this device's Keychain only.
    enum Keychain {
        static let service = "com.ff7recomp.github"

        static func read() -> (login: String, token: String)? {
            let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecReturnData as String: true, kSecReturnAttributes as String: true]
            var out: AnyObject?
            guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? [String: Any],
                  let login = d[kSecAttrAccount as String] as? String, let data = d[kSecValueData as String] as? Data,
                  let token = String(data: data, encoding: .utf8), !token.isEmpty else { return nil }
            return (login, token)
        }

        static func write(login: String, token: String) {
            delete()
            let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: login, kSecValueData as String: Data(token.utf8),
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
            SecItemAdd(q as CFDictionary, nil)
        }

        static func delete() {
            SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
        }
    }
}
