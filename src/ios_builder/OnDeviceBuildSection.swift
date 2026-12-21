import SwiftUI
import UniformTypeIdentifiers

/// Game setup, at the top, when FF7Recomp is signed with a distribution certificate and has no game
/// yet: building here can't work, said before the 3 GB download and the build.
struct DistributionCertificateSection: View {
    var body: some View {
        if OnDeviceBuilder.signedForDistribution && !OnDeviceBuilder.gameLoaded {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Label {
                        Text("Your certificate can't build on this \(Device.name)").font(.headline)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    Text("FF7Recomp is signed with a distribution certificate. iOS lets it start a game built here only with a development certificate. To play, do one of these:")
                    Label("Build on a Mac or Windows PC with FF7Recomp Builder, then install the FF7Recomp.ipa it makes over this app, with the certificate you have.", systemImage: "1.circle.fill")
                    Label("Or install FF7Recomp again signed with a development certificate, then build here.", systemImage: "2.circle.fill")
                }
                .font(.footnote)
                .padding(.vertical, 4)
                Link(destination: BuilderUpdate.releasesPage) {
                    Label("Get FF7Recomp Builder", systemImage: "desktopcomputer")
                }
            }
        }
    }
}

/// Game setup › Game build in FF7RecompOnDevice: the signing certificate, Build, its progress,
/// and closing the app to play once it is built.
struct OnDeviceBuildSection: View {
    @ObservedObject var builder: OnDeviceBuilder
    let filesReady: Bool
    let exe: URL
    @State private var addingCertificate = false
    @State private var confirmForget = false

    var body: some View {
        Section {
            if OnDeviceBuilder.gameLoaded {
                row("checkmark.circle.fill", .green, "Built on this \(Device.name)", nil)
                if builder.hasCertificate { certificateTest }
            } else {
                switch builder.state {
                case .built:
                    row("checkmark.circle.fill", .green, "Built", nil)
                    RestartToPlay()
                case .running(let step, let fraction):
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Building").font(.headline)
                            Spacer()
                            Button("Stop", role: .destructive) { builder.cancel() }.buttonStyle(.borderless)
                        }
                        ProgressView(value: fraction)
                        Text(step).font(.footnote).foregroundStyle(.secondary)
                        Text("Keep FF7Recomp open, with the screen on; it stays on by itself. About 6 minutes on a recent iPhone.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                    log
                case .idle, .failed:
                    if case .failed(let message) = builder.state {
                        row("exclamationmark.triangle.fill", .orange, "The build didn't finish", message)
                        log
                    } else if let why = builder.refusal {
                        row("exclamationmark.triangle.fill", .orange, "iOS didn't load the game",
                            OnDeviceBuilder.signedForDistribution
                            ? "The build finished, but iOS won't start it with a distribution certificate. Building again won't help; see the top of this screen."
                            : "The build finished, but iOS refused it when FF7Recomp started. Remove the certificate, add the one your app store installed FF7Recomp with, and build again: it takes only seconds. If it happens again, share the logs below.")
                        DisclosureGroup("What iOS said") {
                            Text(why)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        .font(.footnote)
                    } else if builder.needsRebuild {
                        row("arrow.triangle.2.circlepath", .orange, "Build the game again",
                            "FF7Recomp was updated, and the game you built is for the version before. Build it again to play: about 6 minutes. Your game files, saves and mods stay.")
                    } else {
                        row("hammer", .secondary, "Not built yet",
                            filesReady ? "Ready to build." : "The build needs the game files first.")
                    }
                    certificate
                    Button {
                        builder.build(exe: exe)
                    } label: {
                        Label("Build the Game on This \(Device.name)", systemImage: "hammer.fill")
                    }
                    .disabled(!filesReady || !builder.hasCertificate)
                    // on this one row, not on the section: a section gives each of its rows the
                    // sheet, and opening them all at once shows none (the first tap did nothing)
                    .sheet(isPresented: $addingCertificate) { CertificateSheet(builder: builder) }
                }
            }
        } header: {
            Text("Game build")
        } footer: {
            Text("FF7Recomp turns your own copy of the game into code for this \(Device.name), here on the \(Device.name), as FF7Recomp Builder does on a computer. It's signed with your own certificate, the one your app store installs FF7Recomp with, so iOS lets it run. It has to be a development certificate. Build again after an FF7Recomp update that asks for it.")
        }
    }

    @ViewBuilder
    private var certificate: some View {
        if builder.hasCertificate {
            HStack {
                Label("Signing certificate added", systemImage: "checkmark.seal")
                Spacer()
                Button("Remove", role: .destructive) { confirmForget = true }.buttonStyle(.borderless)
                    .confirmationDialog("Remove the signing certificate?", isPresented: $confirmForget, titleVisibility: .visible) {
                        Button("Remove", role: .destructive) { builder.forgetCertificate() }
                    } message: {
                        Text("The game you built keeps working. Building again needs the certificate.")
                    }
            }
            certificateTest
        } else {
            Button("Add Signing Certificate…") { addingCertificate = true }
        }
    }

    @ViewBuilder
    private var certificateTest: some View {
        Button { builder.testCertificate() } label: {
            Label("Test Certificate", systemImage: "checkmark.shield")
        }
        if let t = builder.certificateTest {
            Label {
                Text(t.text).font(.footnote).textSelection(.enabled)
            } icon: {
                Image(systemName: t.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(t.ok ? .green : .orange)
            }
        }
    }

    @ViewBuilder
    private var log: some View {
        if !builder.recent.isEmpty {
            Text(builder.recent.joined(separator: "\n"))
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(12)
                .textSelection(.enabled)
        }
    }

    private func row(_ symbol: String, _ tint: Color, _ title: String, _ detail: String?) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(tint).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let detail { Text(detail).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .padding(.vertical, 2)
    }
}

/// The .p12 and its password: checked against this app's own signature, then kept in the Keychain.
/// The file comes from iOS's document picker (copied into the app), or from FF7Recomp's own
/// folder in Files.
private struct CertificateSheet: View {
    @ObservedObject var builder: OnDeviceBuilder
    @Environment(\.dismiss) private var dismiss
    @State private var file: URL?
    @State private var password = ""
    @State private var picking = false

    /// .p12 files in the app's Documents (On My iPhone › FF7Recomp in Files)
    private var inFolder: [URL] {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return ((try? FileManager.default.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? [])
            .filter { ["p12", "pfx"].contains($0.pathExtension.lowercased()) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(file == nil ? "Choose the .p12 File…" : file!.lastPathComponent) { picking = true }
                    ForEach(inFolder, id: \.self) { url in
                        Button {
                            file = url
                        } label: {
                            Label("\(url.lastPathComponent) (in FF7Recomp's folder)",
                                  systemImage: file == url ? "checkmark.circle.fill" : "doc")
                        }
                    }
                    SecureField("The certificate's password", text: $password)
                        .textContentType(.password)
                    Button("Add") {
                        guard let file else { return }
                        builder.importCertificate(file, password: password)
                        if builder.hasCertificate { dismiss() }
                    }
                    .disabled(file == nil)
                    if let e = builder.certificateError {
                        Text(e).font(.footnote).foregroundStyle(.orange)
                    }
                } footer: {
                    Text("The certificate your app store (FlareStore, SideStore, …) installs FF7Recomp with, as a .p12 file, and its password. It has to be a development certificate, not a distribution one. Choose it in Files, or put it in FF7Recomp's folder (Files › On My \(Device.name) › FF7Recomp). FF7Recomp keeps it and its password in this \(Device.name)'s Keychain and uses it only to sign the game it builds.")
                }
            }
            .navigationTitle("Signing Certificate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .sheet(isPresented: $picking) {
                CertificatePicker { url in file = url }.ignoresSafeArea()
            }
        }
    }
}

/// iOS's document picker, copying the chosen file into the app (no security-scoped access needed).
private struct CertificatePicker: UIViewControllerRepresentable {
    let picked: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let types = [UTType(filenameExtension: "p12"), UTType(filenameExtension: "pfx"), .data].compactMap { $0 }
        let p = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        p.allowsMultipleSelection = false
        p.delegate = context.coordinator
        return p
    }

    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(picked: picked) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let picked: (URL) -> Void
        init(picked: @escaping (URL) -> Void) { self.picked = picked }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let u = urls.first { picked(u) }
        }
    }
}

/// After a build: the game loads only when FF7Recomp starts, so the player closes it and opens it
/// again before going on. Two numbered steps and one big button.
struct RestartToPlay: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("The game is built. One more step before you can play:")
                .font(.subheadline.weight(.semibold))
            Label("Tap Close FF7Recomp below.", systemImage: "1.circle.fill")
            Label("Open FF7Recomp again from the Home Screen, then tap Continue.", systemImage: "2.circle.fill")
            Button {
                exit(0)
            } label: {
                Label("Close FF7Recomp", systemImage: "xmark.circle")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.top, 4)
        }
        .font(.footnote)
        .padding(.vertical, 4)
    }
}

/// Shows `content` (Continue) only once the game runs in this app; until then Continue could do
/// nothing, so its place says what comes next: build, wait for the build, or close and reopen.
struct RestartGate<Content: View>: View {
    @ObservedObject var builder: OnDeviceBuilder
    @ViewBuilder let content: () -> Content

    var body: some View {
        if OnDeviceBuilder.gameLoaded {
            content()
        } else if builder.state == .built {
            RestartToPlay()
        } else if builder.running {
            next("hourglass", "The game is being built, in Game build above. The next step shows here when it's done.")
        } else if !OnDeviceBuilder.signedForDistribution {      // else the top of the screen says it
            next("arrow.up.circle", "Next: build the game, in Game build above.")
        }
    }

    private func next(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.footnote.weight(.semibold))
    }
}
