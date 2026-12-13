import Foundation

/// Release numbers as the project writes them ("v0.11.1", "0.12", "0.7a"): the digits compared
/// part by part, then a letter suffix (a fix release, "0.7a" after "0.7").
enum ReleaseVersion {
    static func parts(_ s: String) -> (numbers: [Int], letter: String) {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("v") || t.hasPrefix("V") { t.removeFirst() }
        let digits = t.prefix { $0.isNumber || $0 == "." }
        let numbers = digits.split(separator: ".").compactMap { Int($0) }
        return (numbers, String(t.dropFirst(digits.count)).lowercased())
    }

    /// `a` is a later release than `b`.
    static func newer(_ a: String, than b: String) -> Bool {
        let (na, la) = parts(a), (nb, lb) = parts(b)
        for i in 0..<max(na.count, nb.count) {
            let x = i < na.count ? na[i] : 0, y = i < nb.count ? nb[i] : 0
            if x != y { return x > y }
        }
        return la > lb
    }
}

/// Whether a newer FF7Recomp Builder is out on GitHub than the one that built this app: the
/// launcher shows "Builder Update Available - vX" under Settings, a tap opens the release.
/// Looks at most every six hours (GitHub's public API, no account), keeping the last answer
/// so the row shows at once on the next launch.
@MainActor
final class BuilderUpdate: ObservableObject {
    static let shared = BuilderUpdate()

    static let latestURL = URL(string: "https://api.github.com/repos/eepykith/ff7-recomp-ios/releases/latest")!
    static let releasesPage = URL(string: "https://github.com/eepykith/ff7-recomp-ios/releases/latest")!
    /// The SideStore source (an AltStore-format list of FF7Recomp's releases), attached to each
    /// release by tools/package_ondevice_app.sh: the latest release's copy is always here.
    static let sourceURL = URL(string: "https://github.com/eepykith/ff7-recomp-ios/releases/latest/download/FF7Recomp-source.json")!

    private static let tagKey = "ff7.builderUpdate.tag"
    private static let pageKey = "ff7.builderUpdate.page"
    private static let ipaKey = "ff7.builderUpdate.ipa"
    private static let checkedKey = "ff7.builderUpdate.checked"
    private static let interval: TimeInterval = 6 * 3600

    /// This app's release (its version; a letter release reports its base version).
    let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    /// The newer release ("0.12"), or nil when this app is the latest.
    @Published private(set) var available: String?
    @Published private(set) var page = BuilderUpdate.releasesPage
    /// The release's app (FF7Recomp-X.ipa, the one that builds the game on the device), if it has one.
    @Published private(set) var ipa: URL?

    /// Asks SideStore to install the release's app (it updates this one: same app ID), or opens
    /// the release page when there is no app in it or SideStore isn't here.
    var installLink: URL {
        guard let ipa, var c = URLComponents(string: "sidestore://install") else { return page }
        c.queryItems = [URLQueryItem(name: "url", value: ipa.absoluteString)]
        return c.url ?? page
    }

    /// Adds FF7Recomp's source to an app store that takes it by a link ("sidestore", "altstore"),
    /// which then shows FF7Recomp's updates itself.
    static func addSourceLink(_ scheme: String) -> URL {
        var c = URLComponents(string: "\(scheme)://source")!
        c.queryItems = [URLQueryItem(name: "url", value: sourceURL.absoluteString)]
        return c.url!
    }

    private var checking = false

    private init() {
        let d = UserDefaults.standard
        if let tag = d.string(forKey: Self.tagKey) {
            take(tag, page: d.string(forKey: Self.pageKey), ipa: d.string(forKey: Self.ipaKey))
        }
    }

    func check(force: Bool = false) async {
        let d = UserDefaults.standard
        let last = d.double(forKey: Self.checkedKey)
        guard !checking, force || Date().timeIntervalSince1970 - last > Self.interval else { return }
        checking = true
        defer { checking = false }

        var request = URLRequest(url: Self.latestURL, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("FF7Recomp", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String else { return }
        let html = json["html_url"] as? String
        let assets = json["assets"] as? [[String: Any]] ?? []
        let app = assets.first { ($0["name"] as? String).map { $0.hasPrefix("FF7Recomp-") && $0.hasSuffix(".ipa") } ?? false }?["browser_download_url"] as? String
        d.set(Date().timeIntervalSince1970, forKey: Self.checkedKey)
        d.set(tag, forKey: Self.tagKey)
        d.set(html, forKey: Self.pageKey)
        d.set(app, forKey: Self.ipaKey)
        take(tag, page: html, ipa: app)
    }

    private func take(_ tag: String, page html: String?, ipa app: String? = nil) {
        let shown = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        // a letter release of this version ("0.11a" over 0.11) is not offered: the app can't
        // tell it apart from its base version
        let base = ReleaseVersion.parts(tag).numbers
        let mine = ReleaseVersion.parts(current).numbers
        let sameBase = base.count == mine.count && base == mine
        available = ReleaseVersion.newer(tag, than: current) && !sameBase ? shown : nil
        if let html, let url = URL(string: html) { page = url }
        ipa = app.flatMap(URL.init(string:))
    }
}
