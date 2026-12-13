import SwiftUI
import UIKit

/// A newer FF7Recomp, for a player whose app store isn't SideStore (FlareStore and others): the
/// new app downloaded to Files (FF7Recomp's own folder) and handed to the store, or the repo link
/// to add to the store so it shows FF7Recomp's updates itself.
struct AppUpdateSheet: View {
    @ObservedObject var update: BuilderUpdate
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var progress: Double?
    @State private var saved: URL?
    @State private var failed: String?
    @State private var copied = false
    @State private var task: URLSessionDownloadTask?
    @State private var observation: NSKeyValueObservation?

    var body: some View {
        NavigationStack {
            Form {
                if let ipa = update.ipa {
                    Section {
                        if let saved {
                            Label("Saved in Files › On My \(Device.name) › FF7Recomp › Updates", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            ShareLink(item: saved) {
                                Label("Open in Your App Store…", systemImage: "square.and.arrow.up")
                            }
                        } else if let progress {
                            ProgressView(value: progress) { Text("Downloading…") }
                            Button("Stop", role: .destructive) { task?.cancel(); self.progress = nil }
                        } else {
                            Button {
                                download(ipa)
                            } label: {
                                Label("Download the Update", systemImage: "arrow.down.circle")
                            }
                        }
                        if let failed { Text(failed).font(.footnote).foregroundStyle(.orange) }
                    } header: {
                        Text("Install it from a file")
                    } footer: {
                        Text("Then import it in your app store (FlareStore, SideStore, …), over this FF7Recomp: tap Open in Your App Store and pick it, or import the file from Files. About 70 MB.")
                    }
                }

                Section {
                    Button {
                        UIPasteboard.general.url = BuilderUpdate.sourceURL
                        copied = true
                    } label: {
                        Label(copied ? "Repo Link Copied" : "Copy the Repo Link", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    Text(BuilderUpdate.sourceURL.absoluteString)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                } header: {
                    Text("Or add FF7Recomp's repo")
                } footer: {
                    Text("Add it as a source or repo in your app store, once: it then shows each new FF7Recomp and installs it over this one.")
                }

                Section {
                    Button("What's New on GitHub") { openURL(update.page) }
                } footer: {
                    Text("Your game files, saves and mods stay. When an update changes the engine, FF7Recomp asks you to build the game again (about 6 minutes).")
                }
            }
            .navigationTitle(update.available.map { "FF7Recomp \($0)" } ?? "FF7Recomp Update")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func download(_ url: URL) {
        failed = nil
        progress = 0
        let fm = FileManager.default
        let dir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Updates", isDirectory: true)
        let dest = dir.appendingPathComponent(url.lastPathComponent)
        let t = URLSession.shared.downloadTask(with: url) { tmp, response, error in
            var problem: String?
            if let tmp, (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? false {
                do {
                    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                    // older downloads go: one update at a time
                    for old in (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
                        try? fm.removeItem(at: old)
                    }
                    try fm.moveItem(at: tmp, to: dest)
                } catch {
                    problem = error.localizedDescription
                }
            } else if (error as? URLError)?.code != .cancelled {
                problem = error?.localizedDescription ?? "The download didn't finish."
            }
            Task { @MainActor in
                observation = nil
                progress = nil
                if let problem { failed = problem } else if fm.fileExists(atPath: dest.path) { saved = dest }
            }
        }
        observation = t.progress.observe(\.fractionCompleted) { p, _ in
            let f = p.fractionCompleted
            Task { @MainActor in if progress != nil { progress = f } }
        }
        task = t
        t.resume()
    }
}
