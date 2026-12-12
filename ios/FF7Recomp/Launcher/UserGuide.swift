import SwiftUI
import WebKit

/// Settings › User guide: docs/GUIDE.md as the app carries it (Resources/UserGuide, made by
/// tools/make_user_guide.py), so it opens without internet: its table of contents, a search over
/// every section, and the guide itself.
struct UserGuideSection: Decodable, Identifiable, Hashable {
    let id: String          // the heading's anchor
    let title: String
    let level: Int          // 2 a chapter, 3 and 4 the sections in it
    let chapter: String
    let words: [String]     // everyday words for it, from the guide's A-Z index
    let text: String
}

enum UserGuide {
    static let folder = Bundle.main.bundleURL.appendingPathComponent("UserGuide", isDirectory: true)
    static let page = folder.appendingPathComponent("guide.html")
    static let online = URL(string: "https://github.com/eepykith/ff7-recomp-ios/blob/main/docs/GUIDE.md")!

    static let sections: [UserGuideSection] = {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("sections.json")) else { return [] }
        return (try? JSONDecoder().decode([UserGuideSection].self, from: data)) ?? []
    }()

    /// The chapters, each with its own sections.
    static let chapters: [(head: UserGuideSection, parts: [UserGuideSection])] = {
        var out: [(head: UserGuideSection, parts: [UserGuideSection])] = []
        for s in sections {
            if s.level == 2 { out.append((s, [])) } else if !out.isEmpty { out[out.count - 1].parts.append(s) }
        }
        return out
    }()

    static let loose: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]

    static func terms(_ query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// The sections with every word of the query somewhere in them: a title first, then an index
    /// word, then the text.
    static func search(_ query: String) -> [UserGuideSection] {
        let terms = terms(query)
        guard !terms.isEmpty else { return [] }
        func has(_ s: String, _ t: String) -> Bool { s.range(of: t, options: loose) != nil }
        let ranked = sections.enumerated().compactMap { i, s -> (UserGuideSection, Int, Int)? in
            var score = 0
            for t in terms {
                if has(s.title, t) { score += s.title.range(of: t, options: loose.union(.anchored)) != nil ? 60 : 40 }
                else if s.words.contains(where: { has($0, t) }) { score += 30 }
                else if has(s.text, t) { score += 10 }
                else if has(s.chapter, t) { score += 3 }
                else { return nil }
            }
            let whole = query.trimmingCharacters(in: .whitespaces)
            if s.title.compare(whole, options: loose) == .orderedSame { score += 200 }
            else if has(s.title, whole) || s.words.contains(where: { has($0, whole) }) { score += 50 }
            else if has(s.text, whole) { score += 15 }
            return (s, score, i)
        }
        return ranked.sorted { ($0.1, $1.2) > ($1.1, $0.2) }.map(\.0)
    }

    /// The text around the first word found, with the words in bold.
    static func snippet(_ s: UserGuideSection, _ terms: [String]) -> AttributedString {
        let first = terms.compactMap { s.text.range(of: $0, options: loose)?.lowerBound }.min() ?? s.text.startIndex
        var start = s.text.index(first, offsetBy: -40, limitedBy: s.text.startIndex) ?? s.text.startIndex
        if start > s.text.startIndex, let space = s.text[start..<first].firstIndex(of: " ") { start = s.text.index(after: space) }
        let end = s.text.index(first, offsetBy: 130, limitedBy: s.text.endIndex) ?? s.text.endIndex
        var out = AttributedString((start > s.text.startIndex ? "…" : "") + s.text[start..<end] + (end < s.text.endIndex ? "…" : ""))
        for t in terms {
            var from = out.startIndex
            while from < out.endIndex, let r = out[from...].range(of: t, options: loose) {
                out[r].font = .footnote.bold()
                out[r].foregroundColor = .primary
                from = r.upperBound
            }
        }
        return out
    }
}

/// The table of contents, and the search's results in its place while there is something typed.
struct UserGuideView: View {
    @State private var query = ""

    var body: some View {
        let terms = UserGuide.terms(query)
        List {
            if terms.isEmpty {
                contents
            } else {
                let found = UserGuide.search(query)
                Section {
                    ForEach(found) { s in
                        NavigationLink {
                            UserGuidePage(section: s, terms: terms)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s.title).font(.body.weight(.semibold))
                                if s.level > 2 { Text(s.chapter).font(.caption).foregroundStyle(.tint) }
                                if !s.text.isEmpty {
                                    Text(UserGuide.snippet(s, terms)).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    if !found.isEmpty { Text(found.count == 1 ? "1 result" : "\(found.count) results") }
                }
                if found.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
            }
        }
        .navigationTitle("User guide")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search the guide")
        .autocorrectionDisabled()
    }

    @ViewBuilder private var contents: some View {
        Section("Contents") {
            ForEach(UserGuide.chapters, id: \.head.id) { chapter in
                if chapter.parts.isEmpty {
                    NavigationLink(chapter.head.title) { UserGuidePage(section: chapter.head) }
                } else {
                    DisclosureGroup {
                        NavigationLink("From the start") { UserGuidePage(section: chapter.head) }
                        ForEach(chapter.parts) { s in
                            NavigationLink { UserGuidePage(section: s) } label: {
                                Text(s.title).padding(.leading, s.level > 3 ? 16 : 0)
                            }
                        }
                    } label: {
                        Text(chapter.head.title)
                    }
                }
            }
        }
        Section {
            Link(destination: UserGuide.online) {
                Label("Read it on GitHub", systemImage: "safari")
            }
        } footer: {
            Text("The guide here is the one for the version you have, and works without internet. GitHub has the newest.")
        }
    }
}

/// The guide, opened at a section; the words searched for are marked.
struct UserGuidePage: View {
    let section: UserGuideSection
    var terms: [String] = []
    @StateObject private var model = UserGuidePageModel()

    var body: some View {
        UserGuideWeb(section: section, terms: terms, model: model)
            .ignoresSafeArea(edges: .bottom)
            .overlay { if !model.ready { ProgressView() } }     // iOS takes a moment to start a web view
            .navigationTitle("User guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if model.canGoBack {
                        Button { model.web?.goBack() } label: { Image(systemName: "arrow.uturn.backward") }
                            .accessibilityLabel("Back to where you were")
                    }
                    Button { model.web?.findInteraction?.presentFindNavigator(showingReplace: false) } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Find in the guide")
                }
            }
    }
}

final class UserGuidePageModel: ObservableObject {
    weak var web: WKWebView?
    /// A link in the guide was followed: there is a place to go back to.
    @Published var canGoBack = false
    @Published var ready = false
    var watch: NSKeyValueObservation?
}

private struct UserGuideWeb: UIViewRepresentable {
    let section: UserGuideSection
    let terms: [String]
    let model: UserGuidePageModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    /// Marks the words searched for and goes to the section, once the page's text is there
    /// (its pictures load as they come on screen). Not again on the way back from a link.
    private var open: String {
        let data = (try? JSONSerialization.data(withJSONObject: ["id": section.id, "terms": terms])) ?? Data()
        return """
        (({id, terms}) => {
          if (terms.length) {
            const escaped = terms.map(t => t.replace(/[.*+?^${}()|[\\]\\\\]/g, '\\\\$&'));
            const find = new RegExp('(' + escaped.join('|') + ')', 'gi');
            const walk = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT), nodes = [];
            while (walk.nextNode()) if (walk.currentNode.parentNode.tagName != 'SCRIPT') nodes.push(walk.currentNode);
            for (const n of nodes) {
              const parts = n.data.split(find);
              if (parts.length < 2) continue;
              n.replaceWith(...parts.map((p, i) => {
                if (i % 2 == 0) return p;
                const m = document.createElement('mark');
                m.textContent = p;
                return m;
              }));
            }
          }
          document.getElementById(id)?.scrollIntoView({block: 'start'});
        })(\(String(decoding: data, as: UTF8.self)))
        """
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true              // the short animations play in the page
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.addUserScript(WKUserScript(source: open, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let v = WKWebView(frame: .zero, configuration: config)
        v.isOpaque = false
        v.backgroundColor = .systemBackground
        v.isFindInteractionEnabled = true
        v.navigationDelegate = context.coordinator
        model.web = v
        model.watch = v.observe(\.canGoBack) { [weak model] web, _ in
            let can = web.canGoBack
            DispatchQueue.main.async { model?.canGoBack = can }
        }
        v.loadFileURL(UserGuide.page, allowingReadAccessTo: UserGuide.folder)
        return v
    }

    func updateUIView(_ v: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let model: UserGuidePageModel
        init(model: UserGuidePageModel) { self.model = model }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { model.ready = true }

        // the guide's own links jump within it; the others open in Safari
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated, let u = action.request.url, !u.isFileURL {
                UIApplication.shared.open(u)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }
    }
}
