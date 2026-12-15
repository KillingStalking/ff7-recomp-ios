import SwiftUI

/// Report a problem: a line about what happened (optional), then Send. The report goes to
/// FF7Recomp's GitHub issues with the version, device, mods, settings and the logs in it.
/// Signed in to GitHub (once, in the app): Send posts it. Otherwise the first Send signs in and
/// posts when that's done; or "Open GitHub's form instead" fills in the form. GitHub's pages open
/// in a card over the app (InAppBrowser), so the app keeps its network while the player is there.
struct ReportView: View {
    /// Shown after a crash: says so at the top.
    var afterCrash = false
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var github = GitHubReporter.shared
    @State private var what = ""
    @State private var includeLogs = true
    @State private var sending = false
    @State private var sent: URL?
    @State private var error: String?
    @State private var zip: URL?
    @State private var page: URL?
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            Form {
                if let sent {
                    Section {
                        Label("Report sent. Thank you!", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Button { page = sent } label: { Label("See it on GitHub", systemImage: "safari") }
                    } footer: {
                        Text("Replies to it come to you from GitHub.")
                    }
                } else {
                    form
                }
            }
            .navigationTitle("Report a Problem")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(sent == nil ? "Cancel" : "Done") { github.cancelSignIn(); dismiss() }
                }
            }
            .sheet(item: $zip) { ShareSheet(items: [$0]).ignoresSafeArea() }
            .sheet(item: $github.browser) { InAppBrowser(url: $0).ignoresSafeArea() }
            .sheet(item: $page) { InAppBrowser(url: $0).ignoresSafeArea() }
            .onChange(of: github.error) { if let e = github.error { error = e; github.error = nil } }
            .alert("Couldn't send the report", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
                Button("Open GitHub's Form Instead") { openForm() }
            } message: { Text(error ?? "") }
        }
    }

    @ViewBuilder private var form: some View {
        Section {
            TextField(afterCrash ? "What were you doing when it closed? (optional)" : "What went wrong, and where? (optional)",
                      text: $what, axis: .vertical)
                .lineLimit(3...8)
                .focused($typing)
        } header: {
            Text(afterCrash ? "FF7Recomp closed unexpectedly" : "What happened")
        } footer: {
            Text("A few words help: the place or battle, and what you did just before.")
        }

        Section {
            Toggle("Include logs", isOn: $includeLogs)
            NavigationLink("What's sent") { preview }
        } footer: {
            Text("Posted publicly on GitHub. The logs hold the game's messages, this \(Device.name)'s model and iOS version, your settings and your mods: no names, accounts or saves.")
        }

        Section {
            switch github.state {
            case .signedIn(let login):
                sendButton("Send Report")
                LabeledContent("GitHub") {
                    Menu("@\(login)") { Button("Sign Out", role: .destructive) { github.signOut() } }
                }
            case .waiting(let code, _):
                VStack(alignment: .leading, spacing: 8) {
                    Text("Paste this code on GitHub's page and approve it. The page closes by itself when you're signed in:").font(.subheadline)
                    Text(code).font(.system(.title, design: .monospaced).weight(.semibold)).textSelection(.enabled)
                    HStack { ProgressView(); Text("Waiting for GitHub… the report sends by itself.").foregroundStyle(.secondary) }
                        .font(.footnote)
                }
                Button { github.openVerification() } label: { Label("Copy Code and Open GitHub", systemImage: "safari") }
                Button("Cancel Sign-In", role: .cancel) { github.cancelSignIn() }
            case .signedOut:
                if github.available {
                    Button {
                        typing = false
                        github.signIn { send() }
                    } label: { Label("Sign In to GitHub and Send", systemImage: "paperplane.fill").bold() }
                } else {
                    Button { openForm() } label: { Label("Continue on GitHub", systemImage: "paperplane.fill").bold() }
                }
            }
        } footer: {
            switch github.state {
            case .signedOut where github.available:
                Text("Once only: GitHub shows a code to approve, and FF7Recomp may then open reports for you. It can't do anything else on your account. No GitHub account? It's free to make one there.")
            case .signedOut:
                Text("Opens GitHub's report form with all of this filled in. Sign in there and tap Submit.")
            default:
                EmptyView()
            }
        }

        Section {
            if github.available {
                Button("Open GitHub's Form Instead") { openForm() }
            }
            Button { zip = try? LogBundle.makeZip() } label: { Label("Share Logs as a Zip", systemImage: "square.and.arrow.up") }
        }
    }

    private func sendButton(_ title: String) -> some View {
        Button {
            send()
        } label: {
            HStack {
                Label(title, systemImage: "paperplane.fill").bold()
                if sending { Spacer(); ProgressView() }
            }
        }
        .disabled(sending)
    }

    private var preview: some View {
        ScrollView {
            Text(LogBundle.reportBody(what: what, includeLogs: includeLogs))
                .font(.system(.caption2, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("What's Sent")
    }

    private func send() {
        typing = false
        sending = true
        let title = LogBundle.reportTitle(what), body = LogBundle.reportBody(what: what, includeLogs: includeLogs)
        Task {
            defer { sending = false }
            do { sent = try await github.post(title: title, body: body) } catch { self.error = error.localizedDescription }
        }
    }

    private func openForm() {
        page = LogBundle.prefilledReportURL(what: what)
    }
}

#Preview {
    ReportView(afterCrash: true)
}
