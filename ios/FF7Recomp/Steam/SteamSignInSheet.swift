import SwiftUI

/// Signing in to Steam (Game setup's Download from Steam, Settings › Achievements): the account's
/// user name and password, then Steam Guard as the account has it (approve in the Steam app, on
/// this device too, or type a code). The other phone's QR code and the Builder's code stay as other
/// ways. `signedIn` runs once Steam has said yes.
struct SteamSignInSheet: View {
    @ObservedObject var steam: SteamAchievements
    var signedIn: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var user = ""
    @State private var password = ""
    @State private var code = ""
    @State private var scanning = false

    var body: some View {
        NavigationStack {
            Form {
                switch steam.phase {
                case .idle:
                    account
                    if let error = steam.error { Section { errorText(error) } }
                    others
                case .working(let text):
                    Section {
                        HStack { ProgressView(); Text(text).foregroundStyle(.secondary) }
                    }
                case .steamGuard(let g):
                    steamGuard(g)
                case .qr(let url):
                    Section { SteamQRView(url: url) }
                }
            }
            .navigationTitle("Sign in to Steam")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        steam.cancelSignIn()
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $scanning) {
                BuilderCodeScanner { found in
                    scanning = false
                    steam.signIn(builderCode: found)
                } cancel: {
                    scanning = false
                }
            }
            .onChange(of: steam.accountName) {
                guard steam.accountName != nil else { return }
                dismiss()
                signedIn()
            }
        }
    }

    private var account: some View {
        Section {
            TextField("Steam user name", text: $user)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("Password", text: $password)
                .textContentType(.password)
                .onSubmit(signIn)
            Button("Sign In", action: signIn)
                .disabled(user.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)
        } header: {
            Text("Your Steam account")
        } footer: {
            Text("Your password goes only to Steam, encrypted with Steam's own key; FF7Recomp doesn't keep it. Like the Steam app, FF7Recomp keeps Steam's sign-in in this \(Device.name)'s Keychain. Signing in also turns on Steam achievements (Settings › Achievements, where you can sign out). This uses Steam's own sign-in but isn't an official Steam feature.")
        }
    }

    private var others: some View {
        Section {
            Button("Sign In with Another Phone…") { steam.signIn() }
            Button("Scan the Code from the Builder…") { scanning = true }
        } header: {
            Text("Other ways")
        } footer: {
            Text("Scan a code with the Steam app on another phone, or use the code FF7Recomp Builder shows on a computer.")
        }
    }

    @ViewBuilder
    private func steamGuard(_ g: SteamAchievements.SteamGuard) -> some View {
        if g.approveInApp {
            Section {
                Label("Approve the sign-in in the Steam app", systemImage: "checkmark.shield")
                    .font(.headline)
                Text("Steam sent a sign-in request for FF7Recomp to the Steam app, on this \(Device.name) too. Open the Steam app and approve it; FF7Recomp goes on by itself when you come back.")
                    .font(.callout).foregroundStyle(.secondary)
                HStack { ProgressView(); Text("Waiting for Steam…").foregroundStyle(.secondary) }
            }
        }
        if g.appCode || g.emailCode {
            Section {
                TextField("Code", text: $code)
                    .textContentType(.oneTimeCode)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .onSubmit { steam.submitGuardCode(code) }
                Button("Continue") { steam.submitGuardCode(code) }
                    .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
                if let error = steam.error { errorText(error) }
            } header: {
                Text(g.approveInApp ? "Or type a code" : "Steam Guard")
            } footer: {
                Text(g.appCode
                     ? "The code the Steam app shows under Steam Guard."
                     : "The code Steam emailed to you\(g.emailHint.map { " (\($0))" } ?? "").")
            }
        }
        if g.emailLink {
            Section {
                Text("Open the link Steam emailed you to approve the sign-in; FF7Recomp goes on by itself.")
                HStack { ProgressView(); Text("Waiting for Steam…").foregroundStyle(.secondary) }
            }
        }
    }

    private func errorText(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.orange)
    }

    private func signIn() {
        let name = user.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, !password.isEmpty else { return }
        steam.signIn(user: name, password: password)
        password = ""
        code = ""
    }
}
