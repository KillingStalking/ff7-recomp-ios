import SwiftUI

/// Settings › Game boosters: how the game starts (speed, random battles, Battle+), the Speed
/// button's steps, rewards after battle, and Save anywhere. Written to boosters.txt at Play
/// (GameOptions); the status panel's buttons still change speed and battles while you play.
struct GameBoostersView: View {
    typealias K = GameOptions.Key
    @AppStorage(K.startSpeed) private var startSpeed = 1.0
    @AppStorage(K.speedSteps) private var speedSteps = 0
    @AppStorage(K.frameSkip) private var frameSkip = true
    @AppStorage(K.startNoBattles) private var startNoBattles = false
    @AppStorage(K.startBattlePlus) private var startBattlePlus = false
    @AppStorage(K.expMult) private var expMult = 1
    @AppStorage(K.apMult) private var apMult = 1
    @AppStorage(K.gilMult) private var gilMult = 1
    @AppStorage(K.saveAnywhere) private var saveAnywhere = false

    private static let multipliers = [1, 2, 3, 5, 10]

    var body: some View {
        Form {
            Section {
                Picker("Speed button", selection: $speedSteps) {
                    Text("1×, 2×, 3×").tag(0)
                    Text("1×, 1.5×, 2×, 3×").tag(1)
                    Text("1.5× on or off").tag(2)
                    Text("2× on or off").tag(3)
                    Text("3× on or off").tag(4)
                }
                Picker("Start at", selection: $startSpeed) {
                    Text("1×").tag(1.0)
                    Text("1.5×").tag(1.5)
                    Text("2×").tag(2.0)
                    Text("3×").tag(3.0)
                }
                Toggle("Draw fewer frames when sped up", isOn: $frameSkip)
            } header: {
                Text("Speed")
            } footer: {
                Text("What the status panel's Speed button steps through, and the speed the game starts at. Drawing fewer frames when sped up keeps the game smooth: only the frames 1× would show are drawn.")
            }

            Section {
                Toggle("No random battles", isOn: $startNoBattles)
                Toggle("Battle+", isOn: $startBattlePlus)
            } header: {
                Text("When the game starts")
            } footer: {
                Text("Battle+ keeps the party's HP and MP full in battle, revives anyone who falls, and fills the Limit gauge. Both can be switched on the status panel while you play.")
            }

            Section {
                multiplier("EXP", $expMult)
                multiplier("AP", $apMult)
                multiplier("Gil", $gilMult)
            } header: {
                Text("After battle")
            } footer: {
                Text("Multiplies what each battle gives; the results screen shows the larger amounts.")
            }

            Section {
                Toggle("Save anywhere", isOn: $saveAnywhere)
            } footer: {
                Text("Save is open in the main menu everywhere, not only at save points. What is saved does not change.")
            }

            Section {
                Text("These apply the next time the game starts.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Game boosters")
    }

    private func multiplier(_ name: String, _ value: Binding<Int>) -> some View {
        Picker(name, selection: value) {
            ForEach(Self.multipliers, id: \.self) { Text("\($0)×").tag($0) }
        }
    }
}
