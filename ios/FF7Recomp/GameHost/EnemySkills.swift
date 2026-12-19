import SwiftUI

/// Enemy Skill materia (the core's eskill_json): the 24 skills' names from the game's own text,
/// and every E.Skill materia the player has, each with the skills it has learned (one bit per
/// skill, bit 0 Frog Song .. bit 23 Pandora's Box).
struct ESkills: Decodable, Equatable {
    /// One E.Skill materia: whose it is ("" in the stock), whether they are in the party, and
    /// what it has learned.
    struct Materia: Decodable, Equatable, Hashable {
        var who = "", party = false, bits = 0
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()   // ["Cloud", 1, 5123]
            who = try c.decode(String.self)
            party = try c.decode(Int.self) == 1
            bits = try c.decode(Int.self) & EnemySkills.all
        }
    }
    var n: [String] = []
    var m: [Materia] = []

    init() {}
    private enum CodingKeys: String, CodingKey { case n, m }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        n = (try? c.decodeIfPresent([String].self, forKey: .n)) ?? []
        m = (try? c.decodeIfPresent([Materia].self, forKey: .m)) ?? []
    }

    /// The name of skill `i`, as the game has it (a mod's renaming shows), else the usual one.
    func name(_ i: Int) -> String {
        i < n.count && !n[i].isEmpty ? n[i] : EnemySkills.guide[i].name
    }
    /// E.Skill materia on party members: those that learn in this battle.
    var inParty: [Materia] { m.filter(\.party) }
    /// Skills some E.Skill materia in the party has not learned yet (any of them can still learn).
    var partyMissing: Int { inParty.reduce(0) { $0 | (~$1.bits & EnemySkills.all) } }
    /// Skills learned on any E.Skill materia the player has.
    var learnedAnywhere: Int { m.reduce(0) { $0 | $1.bits } }
}

enum EnemySkills {
    static let all = 0xFFFFFF
    static let alertsKey = "eskillAlerts"

    /// Where each skill can be learned, in our own words: the enemies and places, whether it
    /// needs Manipulate, and a note when a chance can be lost.
    struct Source {
        let name: String
        let from: String
        var manipulate = false
        var missable: String? = nil
    }
    static let guide: [Source] = [
        Source(name: "Frog Song", from: "Touch Me (Gongaga forest), Toxic Frog (Temple of the Ancients), Christopher (Northern Crater, Manipulate)"),
        Source(name: "L4 Suicide", from: "Mu (grassland by the Chocobo Farm), Trickplay (Icicle Inn area). Mu only uses it on a level that's a multiple of 4"),
        Source(name: "Magic Hammer", from: "Razor Weed (grass around Wutai)"),
        Source(name: "White Wind", from: "Zemzelett (around Junon), Wind Wing (Whirlwind Maze)"),
        Source(name: "Big Guard", from: "Beachplug (beaches: Costa del Sol, Gongaga, Gold Saucer)"),
        Source(name: "Angel Whisper", from: "Pollensalta (Northern Crater)", manipulate: true),
        Source(name: "Dragon Force", from: "Dark Dragon (Northern Crater)", manipulate: true),
        Source(name: "Death Force", from: "Adamantaimai (beaches near Wutai)", manipulate: true),
        Source(name: "Flame Thrower", from: "Arkdragon (Mythril Mine), Dragon (Mt. Nibel)"),
        Source(name: "Laser", from: "Death Claw (Corel Prison desert), Dark Dragon (Northern Crater)"),
        Source(name: "Matra Magic", from: "Custom Sweeper (around Midgar), Bullmotor (Corel Prison), Death Machine (Junon path)"),
        Source(name: "Bad Breath", from: "Malboro (Gaea's Cliff, Northern Crater)"),
        Source(name: "Beta", from: "Midgar Zolom (the marsh south of the Chocobo Farm), the only one"),
        Source(name: "Aqualung", from: "Harpy (desert around the Gold Saucer), Serpent (Gelnika), Jenova·LIFE (Forgotten Capital)"),
        Source(name: "Trine", from: "Materia Keeper (Mt. Nibel), Godo (Wutai Pagoda), Stilva (Gaea's Cliff)",
               missable: "Bosses and Gaea's Cliff only: learn it before you leave Gaea's Cliff"),
        Source(name: "Magic Breath", from: "Stilva (Gaea's Cliff), Parasite (Northern Crater, Manipulate)"),
        Source(name: "????", from: "Jersey (Shinra Mansion; don't hurt it too much), Behemoth (Midgar, Sector 8), King Behemoth (Northern Crater)"),
        Source(name: "Goblin Punch", from: "Goblin (Goblin Island)", manipulate: true),
        Source(name: "Chocobuckle", from: "The level 16 Chocobo with two Mandragoras (Chocobo Farm area): feed it greens, then hit it with L4 Suicide"),
        Source(name: "L5 Death", from: "Parasite (Northern Crater)", manipulate: true),
        Source(name: "Death Sentence", from: "Bound Fat (Corel Valley, Manipulate), Sneaky Step and Gi Spector (Cave of the Gi)"),
        Source(name: "Roulette", from: "Death Dealer (Northern Crater)", manipulate: true),
        Source(name: "Shadow Flare", from: "Dragon Zombie (Northern Crater), Ultimate Weapon and Ruby Weapon (when beaten)"),
        Source(name: "Pandora's Box", from: "Dragon Zombie (Northern Crater): it uses it once a game",
               missable: "Once a game: have the E.Skill holder ready the first time you meet a Dragon Zombie"),
    ]

    static func skills(in mask: Int) -> [Int] { (0..<24).filter { mask >> $0 & 1 == 1 } }

    /// What an enemy can teach the party now: (skill, only by Manipulate), new to some E.Skill
    /// materia in the party, or to every one the player has when none is in the party.
    static func teachable(_ e: CompanionSnapshot.Enemy, _ esk: ESkills) -> [(Int, Bool)] {
        let missing = esk.inParty.isEmpty ? ~esk.learnedAnywhere & all : esk.partyMissing
        return skills(in: (e.esk | e.eskm) & missing).map { ($0, e.eskm >> $0 & 1 == 1) }
    }

    static let tint = Color(red: 0.55, green: 0.95, blue: 0.6)
}

/// The line in an enemy's details (PanelEnemyDetails): the Enemy Skills it can teach.
struct ESkillLine: View {
    let enemy: CompanionSnapshot.Enemy
    let esk: ESkills

    var body: some View {
        let teach = EnemySkills.teachable(enemy, esk)
        if !teach.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("E.Skill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CompanionPanel.soft)
                        .frame(width: 58, alignment: .leading)
                    ChipFlow(spacing: 4) {
                        ForEach(teach, id: \.0) { s, manip in
                            Text(esk.name(s) + (manip ? " (Manipulate)" : ""))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(EnemySkills.tint)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 5).fill(Color(red: 0.06, green: 0.3, blue: 0.14)))
                        }
                    }
                }
                Text(esk.inParty.isEmpty
                     ? "No Enemy Skill materia in the party"
                     : "Can use it; learned when it hits the E.Skill holder")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(CompanionPanel.soft.opacity(0.8))
                    .padding(.leading, 66)
            }
        }
    }
}

/// Extras › Enemy Skills: the 24 skills, which E.Skill materia has each, and where to learn the rest.
struct PanelEnemySkills: View {
    let esk: ESkills

    var body: some View {
        let learned = esk.learnedAnywhere
        VStack(alignment: .leading, spacing: 0) {
            if esk.m.isEmpty {
                Text("No Enemy Skill materia yet. The first is in the Shinra Building's lab; this list fills in once you have one.")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(CompanionPanel.soft)
                    .padding(.vertical, 6)
            } else {
                ForEach(esk.m.indices, id: \.self) { i in
                    let m = esk.m[i]
                    HStack {
                        Text(m.who.isEmpty ? "In the stock" : m.who + (m.party ? "" : " (not in the party)"))
                            .foregroundStyle(CompanionPanel.soft)
                        Spacer()
                        Text("\(EnemySkills.skills(in: m.bits).count)/24").monospacedDigit()
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.vertical, 2)
                }
            }
            ForEach(0..<24, id: \.self) { i in
                skill(i, learned: learned >> i & 1 == 1)
            }
        }
    }

    private func skill(_ i: Int, learned: Bool) -> some View {
        let g = EnemySkills.guide[i]
        let owners = esk.m.filter { $0.bits >> i & 1 == 1 }.map { $0.who.isEmpty ? "stock" : $0.who }
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: learned ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(learned ? EnemySkills.tint : CompanionPanel.soft.opacity(0.6))
                Text(esk.name(i)).foregroundStyle(learned ? .white : CompanionPanel.soft)
                if g.manipulate { Text("Manipulate").font(.system(size: 10, weight: .bold)).foregroundStyle(Color(red: 0.88, green: 0.69, blue: 1)) }
                Spacer(minLength: 4)
                if !owners.isEmpty && esk.m.count > 1 {
                    Text(owners.joined(separator: ", ")).font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(CompanionPanel.soft).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .font(.system(size: 13, weight: .semibold))
            if !learned {
                Text(g.from)
                    .font(.system(size: 11)).foregroundStyle(CompanionPanel.soft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 22)
                if let miss = g.missable {
                    Text(miss)
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(red: 1, green: 0.82, blue: 0.29))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 22)
                }
            }
        }
        .padding(.vertical, 5)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1) }
    }
}

/// "Enemy Skill to learn", shown over the top of the picture at the start of a battle.
struct ESkillBanner: View {
    let text: String
    /// Read from across a room: TV type sizes.
    var onTV = false

    var body: some View {
        HStack(spacing: onTV ? 20 : 10) {
            Image(systemName: "sparkles")
                .font(onTV ? .system(size: 40) : .title3)
                .foregroundStyle(EnemySkills.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text("Enemy Skill to learn")
                    .font(onTV ? .system(size: 22, weight: .semibold) : .caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                Text(text)
                    .font(onTV ? .system(size: 30, weight: .semibold) : .callout.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, onTV ? 28 : 14).padding(.vertical, onTV ? 18 : 9)
        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.15)))
        .accessibilityElement(children: .combine)
    }

    /// The banner's text for a battle's enemies, skills not yet announced in this battle only:
    /// "Matra Magic (Custom Sweeper)"; nil when there is nothing new.
    static func text(_ s: CompanionSnapshot, skip: inout Int) -> String? {
        guard !s.esk.inParty.isEmpty else { return nil }   // no one in the party has the materia: nothing to learn with
        var parts: [String] = []
        for e in s.enemies where e.hp > 0 {
            for (i, manip) in EnemySkills.teachable(e, s.esk) where skip >> i & 1 == 0 {
                skip |= 1 << i
                parts.append("\(s.esk.name(i)) (\(e.name.trimmingCharacters(in: .whitespaces))\(manip ? ", Manipulate" : ""))")
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}
