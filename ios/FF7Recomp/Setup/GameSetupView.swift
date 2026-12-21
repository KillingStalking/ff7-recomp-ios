import SwiftUI

/// Setting the game up: FF7Recomp asks for the game files, checks them, confirms them, and
/// Play starts the game. (A build without the game in it also shows how the Mac builds it.)
struct GameSetupView: View {
    @ObservedObject var model: AppModel
    @State private var pickFolder = false
    @State private var steamSignIn = false

    private var continueButton: some View {
        Button {
            model.finishSetup()   // the welcome after a first build here, else the main menu
        } label: {
            Label("Continue", systemImage: "arrow.right")
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!model.canPlay || model.isWorking)
    }

    var body: some View {
        NavigationStack {
            List {
                #if FF7_ONDEVICE_BUILDER
                DistributionCertificateSection()
                #endif

                Section {
                    filesStatus
                    if model.filesBuiltIn {
                        EmptyView()
                    } else if let job = model.job {
                        JobRow(job: job) { model.cancelJob() }
                    } else if !model.hasFiles {
                        Button {
                            if model.steam.signedIn { model.downloadFromSteam() } else { steamSignIn = true }
                        } label: {
                            Label("Download from Steam", systemImage: "arrow.down.circle")
                        }
                        Button {
                            pickFolder = true
                        } label: {
                            Label("Find my FF7 folder…", systemImage: "folder")
                        }
                    }
                } header: {
                    Text("Game files")
                } footer: {
                    if !model.filesBuiltIn {
                    Text("FF7Recomp needs the game files from your own Steam copy. Download from Steam fetches them with your Steam account (about 3.3 GB; Wi-Fi recommended, and keep FF7Recomp open: if it stops, download again to go on where it was). Or copy the FINAL FANTASY VII install folder to this \(Device.name) (Files app: On My \(Device.name), a USB drive or iCloud Drive) and pick it here: the folder as Steam installs it today (\"FINAL FANTASY VII Steam Edition\", the one with ff7 inside). No patch or older version is needed; patched game files are not supported.")
                    }
                }

                if !model.filesBuiltIn {
                    SteamSetupSection(steam: model.steam)
                }

                #if FF7_ONDEVICE_BUILDER
                OnDeviceBuildSection(builder: model.builder, filesReady: model.hasFiles, exe: model.files.exe)

                #else
                if !model.hasGameCode {
                    Section {
                        buildStatus
                        VStack(alignment: .leading, spacing: 8) {
                            Text("This build of FF7Recomp has no game in it. iOS can't compile code on the phone, so FF7Recomp Builder, a Mac app, builds the game from your own Steam copy into an IPA to install instead of this one (github.com/eepykith/ff7-recomp-ios, Releases).")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    } header: {
                        Text("Game build")
                    }
                }
                #endif

                if model.hasFiles {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Game files confirmed", systemImage: "checkmark.seal.fill")
                                .font(.headline)
                                .foregroundStyle(.green)
                            Text("FINAL FANTASY VII from Steam, as Steam installs it today\(model.filesBuiltIn ? ", built into this app from your copy" : ""). Game program checked, with its data in English, French, German and Spanish. Mods are unlocked.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            #if FF7_ONDEVICE_BUILDER
                            // built on this device: the game loads only when the app starts again
                            RestartGate(builder: model.builder) { continueButton }
                            #else
                            continueButton
                            #endif
                        }
                        .padding(.vertical, 6)
                    } footer: {
                        Text("You need your own Steam copy of FINAL FANTASY VII. This app ships no game files and is not affiliated with Square Enix.")
                    }
                } else {
                    Section {
                    } footer: {
                        Text("You need your own Steam copy of FINAL FANTASY VII. This app ships no game files and is not affiliated with Square Enix.")
                    }
                }

                // Settings has this too, but it can't be reached until the game is built
                Section {
                    LogShareButton()
                } header: {
                    Text("Help")
                } footer: {
                    Text("If something here doesn't work: packs the logs and this \(Device.name)'s model and iOS version into a zip to attach to a report. Nothing is sent unless you share it. The logs are also in Files › On My \(Device.name) › FF7Recomp › Logs.")
                }
            }
            .navigationTitle("Game setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if model.canPlay, !model.isWorking {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { model.finishSetup() }
                    }
                }
            }
            .fileImporter(isPresented: $pickFolder, allowedContentTypes: [.folder],
                          allowsMultipleSelection: false) { result in
                model.importFolder(result)
            }
            .sheet(isPresented: $steamSignIn) {
                SteamSignInSheet(steam: model.steam) { model.downloadFromSteam() }
            }
            .alert("Game files", isPresented: Binding(get: { model.message != nil },
                                                      set: { if !$0 { model.message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.message ?? "")
            }
            .onAppear { model.refresh() }
        }
    }

    @ViewBuilder
    private var filesStatus: some View {
        switch model.filesState {
        case .ready:
            StatusRow(symbol: "checkmark.circle.fill", tint: .green, title: "Game files here",
                      detail: "FINAL FANTASY VII (Steam), English, French, German and Spanish")
        case .wrongExe(let sha):
            StatusRow(symbol: "exclamationmark.triangle.fill", tint: .orange, title: "Not the game program Steam installs",
                      detail: "This ff7_en (SHA-1 \(sha)…) is patched or from another release; FF7Recomp is made from the one in today's Steam install (ff7_1.02). Verify the game in Steam, then import the files again.")
        case .missing:
            StatusRow(symbol: "circle.dashed", tint: .secondary, title: "No game files yet", detail: nil)
        }
    }

    @ViewBuilder
    private var buildStatus: some View {
        if model.hasGameCode {
            StatusRow(symbol: "checkmark.circle.fill", tint: .green, title: "Built for this \(Device.name)",
                      detail: "Version \(model.engineVersion)")
        } else {
            StatusRow(symbol: "desktopcomputer", tint: .secondary, title: "Not built yet",
                      detail: model.hasFiles ? "Ready for the Mac build." : "The Mac build needs the game files first.")
        }
    }
}

/// The Steam account Download from Steam uses: who is signed in, Sign Out, or Sign In.
private struct SteamSetupSection: View {
    @ObservedObject var steam: SteamAchievements
    @State private var signingIn = false
    @State private var confirmSignOut = false

    var body: some View {
        Section {
            if let name = steam.accountName {
                LabeledContent("Signed in as", value: name)
                Button("Sign Out of Steam", role: .destructive) { confirmSignOut = true }
                    .confirmationDialog("Sign out of Steam?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                        Button("Sign out", role: .destructive) { steam.signOut() }
                    } message: {
                        Text("Downloading from Steam and Steam achievements need you to sign in again.")
                    }
            } else {
                Button("Sign In to Steam…") { signingIn = true }
            }
        } header: {
            Text("Steam")
        } footer: {
            // the sheet is on this one view, not on the section: a section gives each of its rows
            // the sheet, and opening them all at once shows none (the first tap did nothing)
            Text("Download from Steam and Steam achievements use this account.")
                .sheet(isPresented: $signingIn) { SteamSignInSheet(steam: steam) }
        }
    }
}

private struct StatusRow: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(tint).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

private struct JobRow: View {
    let job: AppModel.Job
    let onStop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(job.title).font(.headline)
                Spacer()
                Button("Stop", role: .destructive, action: onStop).buttonStyle(.borderless)
            }
            if let fraction = job.fraction {
                ProgressView(value: fraction)
                Text("\(job.detail): \(Int((fraction * 100).rounded())) %")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                ProgressView()
                if !job.detail.isEmpty {
                    Text(job.detail).font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    GameSetupView(model: AppModel())
}
