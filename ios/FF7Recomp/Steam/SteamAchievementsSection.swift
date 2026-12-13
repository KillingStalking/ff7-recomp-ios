import CoreImage.CIFilterBuiltins
import SwiftUI
import VisionKit

/// Settings › Achievements › Steam achievements: sign in (opt-in), what Steam has, Sync now, sign out.
struct SteamAchievementsSection: View {
    @ObservedObject var steam: SteamAchievements
    @State private var confirmSignOut = false
    @State private var signingIn = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Section {
            if let name = steam.accountName {
                LabeledContent("Steam account", value: name)
                if steam.total > 0 {
                    NavigationLink { SteamAchievementsList(steam: steam) } label: {
                        LabeledContent("Unlocked on Steam", value: "\(steam.unlocked) of \(steam.total)")
                    }
                }
                if steam.waiting > 0 {
                    LabeledContent("Waiting to be sent", value: "\(steam.waiting)")
                }
                if !steam.lastSent.isEmpty {
                    LabeledContent("Just sent", value: steam.lastSent.joined(separator: ", "))
                }
                if case .working(let text) = steam.phase {
                    HStack { ProgressView(); Text(text).foregroundStyle(.secondary) }
                } else {
                    Button("Sync now") { steam.sync(report: true) }
                }
                Button("Sign out of Steam", role: .destructive) { confirmSignOut = true }
            } else {
                switch steam.phase {
                case .idle:
                    Button("Sign In to Steam…") { signingIn = true }
                case .working(let text):
                    HStack { ProgressView(); Text(text).foregroundStyle(.secondary) }
                case .qr, .steamGuard:
                    Button("Signing in…") { signingIn = true }
                }
            }
            if let error = steam.error {
                Text(error).font(.footnote).foregroundStyle(.orange)
            }
        } header: {
            Text("Steam achievements")
        } footer: {
            Text(steam.signedIn
                 ? "Achievements you earn unlock on your Steam account. Without internet they wait on this \(Device.name) and are sent later. You need to be signed in when the game starts; it applies from the next time the game starts."
                 : "Off until you sign in. Your FF7 achievements then unlock on your Steam account as you play, as on PC. You sign in with your Steam account (Steam Guard as on PC), the code the FF7Recomp Builder shows on your Mac, or a code scanned with the Steam app on another phone. This uses Steam's own sign-in but isn't an official Steam feature.")
        }
        .confirmationDialog("Sign out of Steam?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { steam.signOut() }
        } message: {
            Text("Achievements stop unlocking on Steam. Ones already earned and still waiting are sent after you sign in again.")
        }
        .sheet(isPresented: $signingIn) {
            SteamSignInSheet(steam: steam)
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { steam.refreshCounts() }
        }
    }
}

/// The sign-in challenge, scanned with the Steam app on another phone. (The Steam app on this
/// phone opens the challenge link but doesn't offer to approve it, so there is no button for it.)
struct SteamQRView: View {
    let url: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Scan this code with the Steam app on another phone (Steam Guard › the QR scanner) and approve FF7Recomp. You can leave FF7Recomp while you do; it keeps waiting.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            if let image = Self.qr(url) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 200, height: 200)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Steam sign-in QR code")
            }
            Text("Waiting for Steam…").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    static func qr(_ text: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage,
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// The camera, looking for the Builder's sign-in code (Steam Cloud Sync and Achievements Login).
struct BuilderCodeScanner: View {
    let found: (String) -> Void
    let cancel: () -> Void

    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported, DataScannerViewController.isAvailable {
                    CodeCamera(found: found)
                        .ignoresSafeArea(edges: .bottom)
                } else {
                    ContentUnavailableView("The camera isn't available",
                                           systemImage: "camera",
                                           description: Text("Allow FF7Recomp to use the camera in the Settings app (Privacy & Security › Camera), then try again."))
                }
            }
            .navigationTitle("Scan the Builder's Code")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top) {
                Text("In the FF7Recomp Builder on your Mac: Steam Cloud Sync and Achievements Login.")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.horizontal).padding(.vertical, 6)
                    .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
            }
        }
    }
}

private struct CodeCamera: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let v = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                          qualityLevel: .balanced,
                                          isHighlightingEnabled: true)
        v.delegate = context.coordinator
        try? v.startScanning()
        return v
    }

    func updateUIViewController(_ v: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ v: DataScannerViewController, coordinator: Coordinator) {
        v.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        private var done = false
        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ v: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for case .barcode(let b) in items {
                if let s = b.payloadStringValue, s.hasPrefix("FF7RECOMP-STEAM") {
                    done = true
                    v.stopScanning()
                    found(s)
                    return
                }
            }
        }
    }
}
