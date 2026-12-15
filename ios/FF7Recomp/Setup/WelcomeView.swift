import SwiftUI

/// The first launch of an IPA the Builder made, or the first Continue after building the game on
/// this device: instead of the game files' status this says what is ready and where things are,
/// with Play.
struct WelcomeView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        GeometryReader { screen in
            let statusBar = screen.safeAreaInsets.top
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HomeHero(art: model.homeArt, canPlay: model.canPlay, play: nil, titleOpacity: titleOpacity)
                        // the title sits about 175 pt down the art: it fades out before it
                        // reaches the clock, as a large title does
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .scrollView).minY } action: { top in
                            let clearance = top + 175 - statusBar   // the title's top below the status bar
                            titleOpacity = min(max((clearance - 8) / 40, 0), 1)
                        }

                    VStack(alignment: .leading, spacing: 18) {
                        Text("Your FINAL FANTASY VII is ready")
                            .font(.title2.bold())
                            .padding(.top, 20)

                        point("checkmark.seal.fill", .green, "Built from your own Steam copy",
                              "The game program and its data in English, French, German and Spanish are checked and in this app.")
                        point("gamecontroller.fill", .accentColor, "Play with touch or a controller",
                              "The on-screen pad and a connected controller work together. Move and resize the pad in Settings › Controls › Size and layout.")
                        point("puzzlepiece.extension.fill", .purple, "Mods are unlocked",
                              "Mods › Get Mods downloads 7th Heaven mods; your own .iro files go in the Files app › FF7Recomp › Mods.")
                        point("trophy.fill", Color(red: 0.85, green: 0.65, blue: 0.15), "Steam achievements, if you like",
                              "Settings › Achievements › Sign In to Steam…; your achievements then unlock on Steam.")
                        point("folder.fill", .orange, "Your saves are yours",
                              "Saves, save states and mods are in the Files app › On My \(Device.name) › FF7Recomp, ready to back up.")

                        Button {
                            model.play()
                        } label: {
                            Label("Play", systemImage: "play.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.2, green: 0.62, blue: 0.45))
                        .controlSize(.large)
                        .disabled(!model.canPlay)
                        .padding(.top, 6)

                        Button("Go to the Home Screen") { model.continueToLauncher() }
                            .frame(maxWidth: .infinity)

                        Text("You need your own Steam copy of FINAL FANTASY VII. This app ships no game files and is not affiliated with Square Enix.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 24)
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: 640, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(Color(.systemGroupedBackground))
    }

    @State private var titleOpacity = 1.0

    private func point(_ symbol: String, _ tint: Color, _ title: String, _ detail: String) -> some View {
        FeatureRow(symbol: symbol, tint: tint, title: title, detail: detail)
    }
}
