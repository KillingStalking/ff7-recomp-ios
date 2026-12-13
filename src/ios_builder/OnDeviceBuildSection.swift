import SwiftUI
import UniformTypeIdentifiers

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
                }
            }
        } header: {
            Text("Game build")
        } footer: {
            Text("FF7Recomp turns your own copy of the game into code for this \(Device.name), here on the \(Device.name), as FF7Recomp Builder does on a computer. It's signed with your own certificate, the one your app store installs FF7Recomp with, so iOS lets it run. Build again after an FF7Recomp update that asks for it.")
        }
        .sheet(isPresented: $addingCertificate) { CertificateSheet(builder: builder) }
        .confirmationDialog("Remove the signing certificate?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Remove", role: .destructive) { builder.forgetCertificate() }
        } message: {
            Text("The game you built keeps working. Building again needs the certificate.")
        }
    }

    @ViewBuilder
    private var certificate: some View {
        if builder.hasCertificate {
            HStack {
                Label("Signing certificate added", systemImage: "checkmark.seal")
                Spacer()
                Button("Remove", role: .destructive) { confirmForget = true }.buttonStyle(.borderless)
            }
        } else {
            Button("Add Signing Certificate…") { addingCertificate = true }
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
                    Text("The certificate your app store (FlareStore, SideStore, …) installs FF7Recomp with, as a .p12 file, and its password. Choose it in Files, or put it in FF7Recomp's folder (Files › On My \(Device.name) › FF7Recomp). FF7Recomp keeps it and its password in this \(Device.name)'s Keychain and uses it only to sign the game it builds.")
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

/// Shows the close-and-reopen steps in place of `content` (Continue) once a build is done and
/// before the app has started again with it.
struct RestartGate<Content: View>: View {
    @ObservedObject var builder: OnDeviceBuilder
    @ViewBuilder let content: () -> Content

    var body: some View {
        if builder.state == .built && !OnDeviceBuilder.gameLoaded {
            RestartToPlay()
        } else {
            content()
        }
    }
}
