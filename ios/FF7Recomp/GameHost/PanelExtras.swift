import SwiftUI

/// The Extras tab (as FF7Recomp for Android's bottom screen, 1.1.0 and #71): the boosters as big
/// switches, a banner while a countdown runs, the save's counters and the date points.
struct PanelExtras: View {
    let state: CompanionSnapshot

    private static let gold = Color(red: 1, green: 0.82, blue: 0.29)
    private static let pink = Color(red: 1, green: 0.56, blue: 0.69)
    private static let label = Color(red: 0.78, green: 0.8, blue: 0.9)

    // the core's companion commands (companion.cpp): 1 speed, 4 random battles, 5 Battle+, 6 slow
    private enum Command: Int32 { case speed = 1, battles = 4, battlePlus = 5, slow = 6 }

    @State private var skillsOpen = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if state.stats.countdown > 0 {
                    let cd = state.stats.countdown
                    HStack {
                        Text("Countdown")
                        Spacer()
                        Text(String(format: "%d:%02d left", cd / 60, cd % 60)).monospacedDigit()
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Self.gold)
                    .padding(.horizontal, 12).frame(minHeight: 34)
                    .ff7Window(highlight: Self.gold.opacity(0.2))
                    .padding(.bottom, 8)
                }
                switches
                    .padding(.bottom, 8)
                row("Battles fought", state.stats.battles.formatted())
                row("Escapes", state.stats.escapes.formatted())
                row("Enemies defeated", state.stats.kills.formatted())
                row("Chocobo races won", state.stats.races.formatted())
                row("Key items", "\(state.keys.count)")
                if !state.love.isEmpty {
                    dates.padding(.top, 10)
                }
                enemySkills.padding(.top, 10)
            }
            .padding(10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ff7Window()
        .disabled(state.ready != 1)
    }

    // ---- the boosters ------------------------------------------------------------------------

    private var switches: some View {
        let speed = max(1, state.speed)
        let items: [(String, String, Bool, Command)] = [
            ("Speed", speed > 1 ? "\(state.speedx.isEmpty ? "\(speed)" : state.speedx)×" : "OFF", speed > 1, .speed),
            ("Slow", state.slow > 0 ? Self.slowText(state.slow) : "OFF", state.slow > 0, .slow),
            ("No battles", state.noenc == 1 ? "ON" : "OFF", state.noenc == 1, .battles),
            ("Battle+", state.bplus == 1 ? "ON" : "OFF", state.bplus == 1, .battlePlus),
        ]
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                let (name, value, on, cmd) = items[i]
                Button { ff7_ios_companion_command(cmd.rawValue) } label: {
                    HStack(spacing: 6) {
                        Text(name).font(.system(size: 13, weight: .semibold))
                        Text(value).font(.system(size: 12, weight: .semibold)).foregroundStyle(on ? Self.gold : Self.label)
                    }
                    .foregroundStyle(on ? Self.gold : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .ff7Window()
                    .overlay {
                        if on { RoundedRectangle(cornerRadius: 7).strokeBorder(Self.gold, lineWidth: 2) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private static func slowText(_ percent: Int) -> String {
        percent == 50 ? "½×" : percent == 25 ? "¼×" : "\(percent)%"
    }

    // ---- the counters ------------------------------------------------------------------------

    private func row(_ name: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(name).foregroundStyle(Self.label)
                Spacer()
                Text(value).foregroundStyle(.white).monospacedDigit()
            }
            .font(.system(size: 13, weight: .semibold))
            .padding(.vertical, 6)
            Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
        }
    }

    // ---- Enemy Skills: how many are learned; a tap lists all 24 and where to learn them ----

    private var enemySkills: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { skillsOpen.toggle() }
            } label: {
                HStack {
                    Text("Enemy Skills").font(.system(size: 13, weight: .bold)).foregroundStyle(Self.gold)
                    Spacer()
                    Text("\(EnemySkills.skills(in: state.esk.learnedAnywhere).count)/24")
                        .font(.system(size: 13, weight: .semibold)).monospacedDigit()
                    Image(systemName: skillsOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .bold)).foregroundStyle(Self.label)
                }
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(skillsOpen ? "Hides the list" : "Lists all 24 and where to learn them")
            if skillsOpen { PanelEnemySkills(esk: state.esk) }
        }
    }

    // ---- date points (#71): who Cloud is closest to; the highest goes on the Gold Saucer date ----

    private var dates: some View {
        let best = state.love.indices.max { state.love[$0].points < state.love[$1].points }
        let fallback = ["Aerith", "Tifa", "Yuffie", "Barret"]
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Date points").font(.system(size: 13, weight: .bold)).foregroundStyle(Self.gold)
                Spacer()
                Text("highest = Gold Saucer date").font(.system(size: 10, weight: .semibold)).foregroundStyle(Self.label.opacity(0.7))
            }
            .padding(.bottom, 4)
            ForEach(state.love.indices, id: \.self) { i in
                let d = state.love[i]
                let lead = i == best && d.points > 0
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        HStack(spacing: 4) {
                            if lead { Image(systemName: "heart.fill").font(.system(size: 11)) }
                            Text(d.name.isEmpty && i < fallback.count ? fallback[i] : d.name).lineLimit(1)
                        }
                        .foregroundStyle(lead ? Self.pink : Self.label)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        CompanionPanel.bar(Double(d.points) / 255, lead ? Self.pink : Color(red: 0.44, green: 0.56, blue: 0.82), height: 5)
                            .frame(maxWidth: .infinity)
                            .clipShape(Capsule())
                        Text("\(d.points)").foregroundStyle(.white).monospacedDigit()
                            .frame(minWidth: 30, alignment: .trailing)
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.vertical, 6)
                    Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
                }
            }
        }
    }
}
