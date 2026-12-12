import SwiftUI

/// "Steam Cloud Sync and Achievements Login…": signs the Builder in to Steam if it isn't yet (the
/// QR code, as for the download), then shows the code FF7Recomp on the iPhone scans to sign in
/// with the same account (Settings › Achievements › Scan the Code from the Builder).
struct SteamCodeView: View {
    @ObservedObject var steam: SteamDownloader
    @Environment(\.dismiss) private var dismiss
    @State private var code: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Steam Cloud and Achievements on Your iPhone").font(.title2.bold())
            Text("FF7Recomp on your iPhone can sync your saves with Steam Cloud and unlock your FF7 achievements on your Steam account. It signs in with this code, using the Builder's Steam sign-in: no password, no second phone.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            switch steam.state {
            case .connecting(let text):
                HStack { ProgressView().controlSize(.small); Text(text) }
            case .qr(let url):
                HStack(alignment: .top, spacing: 18) {
                    if let img = steamQRImage(url) {
                        Image(nsImage: img).interpolation(.none).resizable().frame(width: 200, height: 200)
                            .accessibilityLabel("Steam sign-in QR code")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("First, sign the Builder in to Steam").font(.headline)
                        Text("In the Steam app on your phone: Steam Guard › Scan a QR code, then approve FF7Recomp Builder. The code changes every so often; scan the one shown.")
                            .font(.callout).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack { ProgressView().controlSize(.small); Text("Waiting for your approval…").font(.callout) }
                    }
                }
            case .failed(let message):
                Label("The sign-in did not finish", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange).font(.headline)
                Text(message).font(.callout).textSelection(.enabled)
            default:
                if let code {
                    codeView(code)
                } else if steam.accountName != nil {
                    HStack { ProgressView().controlSize(.small); Text(SteamDownloader.readingText) }
                } else if steam.accountName == nil {
                    Text("The Builder isn't signed in to Steam yet. You sign in once by scanning a QR code with the Steam app on your phone; you never type your Steam password into FF7Recomp.")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                if steam.accountName == nil, !steam.running {
                    Button("Sign In to Steam") { steam.signIn() }
                }
                Spacer()
                if steam.running {
                    Button("Stop", role: .destructive) { steam.stop() }
                }
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 600)
        .task(id: steam.accountName) { code = await steam.iPhoneCode() }
    }

    private func codeView(_ code: String) -> some View {
        HStack(alignment: .top, spacing: 18) {
            if let img = steamQRImage(code) {
                Image(nsImage: img).interpolation(.none).resizable().frame(width: 240, height: 240)
                    .accessibilityLabel("Steam sign-in code for the iPhone")
            }
            VStack(alignment: .leading, spacing: 8) {
                if let name = steam.accountName {
                    Text("Signed in to Steam as \(name)").font(.headline)
                }
                Text("On the iPhone: FF7Recomp › Settings › Achievements › Scan the Code from the Builder, then point the camera here. The code works for 10 minutes.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("It carries your Steam sign-in: don't photograph it or show it to anyone.")
                    .font(.callout).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                if steam.signInNotSaved { KeychainNotSavedNote() }
                Button("New Code") { Task { self.code = await steam.iPhoneCode() } }
            }
        }
    }
}
