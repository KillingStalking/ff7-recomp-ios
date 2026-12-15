import SwiftUI

/// The game's battle menu, as the snapshot's "bm" gives it (the core's
/// src/ffnx_port/battle_menu.cpp, read from the game's own memory, so mods that change
/// commands, spells, items or Limits show here as they changed them).
struct BattleMenuState: Decodable, Equatable {
    struct Command: Decodable, Equatable { var id = 0, c = 0, r = 0, n = "" }
    struct Entry: Decodable, Equatable { var n = "", c = "", g = 0, e = 0 }
    struct List: Decodable, Equatable {
        var cols = 1, col = 0, row = 0, top = 0, shown = 0
        var items: [Entry] = []
        /// The entry the game's cursor is on.
        var cursor: Int { (top + row) * max(1, cols) + col }
    }
    struct Target: Decodable, Equatable {
        var cur = 0, mode = 0, mask = 0
        /// The game's targeting flags: 0x02 means the hand starts on the enemies (Attack, attack
        /// magic); without it, on the party (Cure, Potion...). Older cores do not send it.
        var flags = 0
        var forEnemies: Bool { flags & 2 != 0 }
        /// Aimed at several: 4 everyone, 5 the party, 6 the enemies. Without the 4 it is one
        /// target: 0 anyone, 1 one of the party, 2 one enemy (most Limits).
        var allEnemies: Bool { mode == 4 || mode == 6 }
        /// The actors this can be aimed at: a Limit (flag 0x10) keeps to its side.
        var reach: Int {
            guard flags & 0x10 != 0, mode & 3 != 0 else { return mask }
            return mask & (mode & 3 == 1 ? 0xF : 0x3F0)
        }

        init() {}
        private enum CodingKeys: String, CodingKey { case cur, mode, mask, flags }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            cur = try c.decode(Int.self, forKey: .cur)
            mode = try c.decode(Int.self, forKey: .mode)
            mask = try c.decode(Int.self, forKey: .mask)
            flags = try c.decodeIfPresent(Int.self, forKey: .flags) ?? 0
        }
    }

    /// The open window: -1 nobody choosing, 0 a target, 1 the commands, 2 Change, 3 Defend,
    /// 4 E.Skill, 5 Item, 6 Magic, 7 Summon, 0x18 Limit; others (slot reels, ...) are left to the pad.
    var st = -1
    /// The party slot choosing (0-2), or -1.
    var who = -1
    var cc: [Int] = [0, 0]
    var cmds: [Command] = []
    var list: List?
    var tgt: Target?
    var busy = 0
    /// The most commands past the first column any party member has (columns = 1 + (xmax + 3) / 4).
    var xmax = 0
    /// The battle's Limit gauges (0-255) for slots 0-2, and the bits of those whose Limit is ready
    /// (the party's own `limit` is the last battle's).
    var lim: [Int] = []
    var limReady = 0

    var choosing: Bool { st >= 0 && who >= 0 }

    /// Someone is choosing in a window BattleMenuView doesn't draw (Tifa's and Cait Sith's slot
    /// reels, ...): the game's own is the one to look at, with the pad.
    var needsPad: Bool { choosing && st > 3 && list == nil }

    /// A party slot's Limit gauge in this battle, 0...1 (1 when ready).
    func limit(_ slot: Int) -> Double {
        if limReady & (1 << slot) != 0 { return 1 }
        return slot < lim.count ? min(254, Double(lim[slot])) / 255 : 0
    }

    private enum CodingKeys: String, CodingKey { case st, who, cc, cmds, list, tgt, busy, xmax, lim, limReady = "ready" }
    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        st = try c.decodeIfPresent(Int.self, forKey: .st) ?? -1
        who = try c.decodeIfPresent(Int.self, forKey: .who) ?? -1
        cc = try c.decodeIfPresent([Int].self, forKey: .cc) ?? [0, 0]
        cmds = try c.decodeIfPresent([Command].self, forKey: .cmds) ?? []
        list = try c.decodeIfPresent(List.self, forKey: .list)
        tgt = try c.decodeIfPresent(Target.self, forKey: .tgt)
        busy = try c.decodeIfPresent(Int.self, forKey: .busy) ?? 0
        xmax = try c.decodeIfPresent(Int.self, forKey: .xmax) ?? 0
        lim = try c.decodeIfPresent([Int].self, forKey: .lim) ?? []
        limReady = try c.decodeIfPresent(Int.self, forKey: .limReady) ?? 0
    }
}

/// Taps for the battle menu. None is a command of its own: the game thread presses the d-pad
/// toward what was tapped, a step at a time, then OK (ff7_bm_tap), so the game's menu and its
/// cursor stay the truth and the real pad keeps working.
enum BattleTap {
    static func command(column: Int, row: Int) { ff7_ios_battle_tap(1, Int32(column), Int32(row)) }
    static func change() { ff7_ios_battle_tap(2, 0, 0) }
    static func defend() { ff7_ios_battle_tap(3, 0, 0) }
    static func entry(_ index: Int, window: Int) { ff7_ios_battle_tap(4, Int32(index), Int32(window)) }
    static func target(actor: Int) { ff7_ios_battle_tap(5, Int32(actor), 0) }
    static func back() { ff7_ios_battle_tap(6, 0, 0) }
    /// OK on the targets as the game aims them: one, a whole side (an All-linked spell) or everyone.
    static func confirm() { ff7_ios_battle_tap(9, 0, 0) }
    /// The menu to another party member with full ATB: the engine presses Triangle once per
    /// member in between, waiting for the game to take each press.
    static func switchTo(slot: Int) { ff7_ios_battle_tap(8, Int32(slot), 0) }
}

/// The touch battle menu, in the status panel while a party member chooses: their commands
/// (with Change and Defend), then the open list (Magic, Summon, E.Skill, Item, Limit), then
/// the targets. The game's cursor is highlighted, however it got there.
struct BattleMenuView: View {
    let menu: BattleMenuState
    let party: [CompanionSnapshot.Member]
    let enemies: [CompanionSnapshot.Enemy]
    /// The command buttons' height: the battle tray (BattleTray.swift) makes them smaller to
    /// fit below the fighters.
    var rowHeight: CGFloat = 38
    /// The battle tray's layout: across a whole screen and short, so items go in four columns and
    /// every target in one row (spells keep the game's places, and the commands
    /// their usual layout, at the tray's row height).
    var wide = false

    /// Settings › Status panel: the hand beside the game's cursor (the gold outline stays).
    static let handKey = "ff7.battleHand"
    @AppStorage(BattleMenuView.handKey) private var hand = true

    private static let cursorTint = Color(red: 1, green: 0.85, blue: 0.3).opacity(0.28)
    private static let grey = Color(red: 0.5, green: 0.56, blue: 0.69)

    /// The elements of what is being aimed (as Android's bottom screen): the list entry the
    /// game's cursor was last on (a spell, a summon, an E.Skill...), 0 after a plain command.
    /// The core sends no list while aiming, so it is kept from before; the static keeps it when
    /// the view is made again (a tab switched back).
    @State private var pickedElem = BattleMenuView.lastElem
    @MainActor private static var lastElem = 0

    /// The tray's targets: the party's, not the enemies' (BattleTray's Party key).
    var showsParty = false
    /// The tray has OK outside the window.
    var okOutside = false

    var body: some View {
        VStack(spacing: 6) {
            // the tray has no room for a title, and the commands need none (whose turn it is
            // shows above them); a list or the targets get theirs, with Back beside it
            if !wide && menu.st != 1 && menu.st != 2 && menu.st != 3 { HStack {
                Text(title).font(.system(size: 14, weight: .bold)).lineLimit(1)
                Spacer(minLength: 6)
                if menu.st != 1 && menu.st != 2 && menu.st != 3 {
                    Button { BattleTap.back() } label: {
                        Label("Back", systemImage: "chevron.backward")
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 10).frame(minHeight: 30)
                            .ff7Window()
                    }
                    .buttonStyle(BattleButtonStyle())
                }
            } }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .onAppear { notePick(menu) }
        .onChange(of: menu) { _, m in notePick(m) }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ff7Window(limit: menu.st == 0x18)
        .opacity(menu.busy == 1 ? 0.85 : 1)
    }

    private var title: String {
        switch menu.st {
        case 0: return "Target"
        case 4: return "E.Skill"
        case 5: return "Item"
        case 6: return "Magic"
        case 7: return "Summon"
        case 0x18: return "Limit"
        default: return menu.who < party.count ? party[menu.who].name : ""
        }
    }

    @ViewBuilder
    private var content: some View {
        switch menu.st {
        case 1, 2, 3: commands
        case 0: if wide { wideTargets } else { targets }
        default:
            if let list = menu.list { entries(list) } else { padOnly }   // BattleMenuState.needsPad
        }
    }

    // ---- commands ----------------------------------------------------------------------------

    /// The game's own command window, as Android 2.0.30 draws it: columns of four rows (column 0
    /// Attack or Limit, Magic, Summon, Item; the others the materia's commands), Change on the
    /// left and Defend on the right, where the game's Left and Right take the cursor, so the pad
    /// moves the highlight the way the buttons look. A command a character lacks stays an empty
    /// place, and there are as many columns as the party member with the most needs, so nothing
    /// moves when the turn passes.
    private var commands: some View {
        let cols = min(4, max(1 + (max(0, menu.xmax) + 3) / 4, (menu.cmds.map(\.c).max() ?? 0) + 1))
        let rowH = rowHeight, gap: CGFloat = 5
        // the tray is short: each column of four goes in two columns of two (rows 0-1, then 2-3)
        let rows = wide ? 2 : 4
        let shown = wide ? cols * 2 : cols
        let on = { (col: Int, row: Int) in menu.st == 1 && menu.cc.count == 2 && menu.cc[0] == col && menu.cc[1] == row }
        // the buttons grow to fill the window: on the panel from 38 up, as tall as it has room for
        // (TV mode, an upright Duo), in the tray from its row height up to 96
        let grid = { (rowH: CGFloat) -> AnyView in
            let gridH = CGFloat(rows) * rowH + CGFloat(rows - 1) * gap
            return AnyView(
            GeometryReader { geo in
                let side = min(90, geo.size.width * (shown > 2 ? 0.13 : 0.17))
                HStack(spacing: gap) {
                    commandButton("\u{2039} Change", color: Self.smallCommand, on: menu.st == 2, small: true) { BattleTap.change() }
                        .frame(width: side, height: gridH)
                    HStack(spacing: gap) {
                        ForEach(0..<shown, id: \.self) { place in
                            VStack(spacing: gap) {
                                ForEach(0..<rows, id: \.self) { line in
                                    let col = wide ? place / 2 : place
                                    let row = wide ? (place % 2) * 2 + line : line
                                    if let cmd = menu.cmds.first(where: { $0.c == col && $0.r == row }) {
                                        commandButton(cmd.n.isEmpty ? "?" : cmd.n, color: Self.commandColor(cmd.id),
                                                      on: on(col, row), small: shown > 2, limit: cmd.id == Self.limitCommand) {
                                            BattleTap.command(column: col, row: row)
                                        }
                                        .frame(height: rowH)
                                    } else {
                                        // a place this character doesn't have: a faint outline, so the others stay put
                                        RoundedRectangle(cornerRadius: min(rowH * 0.22, Self.maxRadius))
                                            .strokeBorder(Color.white.opacity(0.19), lineWidth: 1)
                                            .frame(height: rowH)
                                    }
                                }
                            }
                        }
                    }
                    commandButton("Defend \u{203A}", color: Self.defendColor, on: menu.st == 3, small: true) { BattleTap.defend() }
                        .frame(width: side, height: gridH)
                }
            }
            .frame(height: gridH)
            .padding(.horizontal, 2)   // the cursor sits over Change's edge
            .padding(.vertical, 2))
        }
        if wide {
            // the tray: its two rows fill the height it has; only when that is less than the
            // tray's row height do they scroll
            return AnyView(GeometryReader { g in
                let fit = (g.size.height - 4 - gap) / 2
                if fit >= rowH {
                    grid(min(fit, 96))
                } else {
                    ScrollView { grid(rowH) }
                }
            })
        }
        return AnyView(GeometryReader { g in
            grid(max(rowH, (g.size.height - 4 - CGFloat(rows - 1) * gap) / CGFloat(rows)))
        })
    }

    /// The tray's targets, one side at a time so the names have the room: the enemies from the top
    /// down, each with its full name (A, B, C... when names repeat) and HP, in two columns when
    /// there are more than three, so all six fit; or the party (the tray's Party key changes
    /// sides). Then OK, large and green, unless the tray has it outside the window.
    private var wideTargets: some View {
        let t = menu.tgt ?? .init()
        let foes = enemies.filter { $0.hp > 0 }
        let names = Self.listNames(foes)
        let lead: CGFloat = hand ? 14 : 4
        return GeometryReader { g in
            let okW: CGFloat = okOutside ? 0 : 80
            HStack(spacing: 0) {
                Group { if showsParty {
                    VStack(spacing: 4) {
                        ForEach(party.indices, id: \.self) { i in
                            targetCell(party[i].name, actor: i, t: t, big: true, height: (g.size.height - 16) / 3)
                        }
                    }
                    .padding(.vertical, 4).padding(.leading, lead).padding(.trailing, 4)
                } else {
                    enemyTargets(foes, names: names, t: t, columns: foes.count > 3 ? 2 : 1, lead: lead, height: g.size.height)
                } }
                .frame(width: max(0, g.size.width - (okOutside ? 0 : okW + 4)))
                if !okOutside {
                    Self.okButton.frame(width: okW).padding(.vertical, 4).padding(.trailing, 4)
                }
            }
        }
    }

    /// OK at the targets: the action on what the game is aiming at.
    static var okButton: some View {
        Button { BattleTap.confirm() } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 9).fill(Color(hex: 0x2E8A4A))
                RoundedRectangle(cornerRadius: 9).strokeBorder(Color.white.opacity(0.8), lineWidth: 1.5)
                Text("OK").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 1, x: 0, y: 1)
            }
        }
        .buttonStyle(BattleButtonStyle())
    }

    /// Whether the tray lists the party rather than the enemies: the side the action is meant for,
    /// or with the Party / Enemies key the other; only a side that can be aimed at.
    static func showsParty(_ menu: BattleMenuState, otherSide: Bool) -> Bool {
        guard let t = menu.tgt else { return false }
        guard canChangeSides(menu) else { return t.reach & 0x3F0 == 0 }
        return t.forEnemies == otherSide
    }

    /// The action can be aimed at both sides.
    static func canChangeSides(_ menu: BattleMenuState) -> Bool {
        guard let t = menu.tgt else { return false }
        return t.reach & 0x7 != 0 && t.reach & 0x3F0 != 0
    }

    /// The enemies to aim at, three rows to the tray's height; more scroll, inside the window,
    /// keeping the game's cursor in view.
    private func enemyTargets(_ foes: [CompanionSnapshot.Enemy], names: [String], t: BattleMenuState.Target,
                              columns: Int, lead: CGFloat, height: CGFloat) -> some View {
        let rowH = max(24, min(38, (height - 8 - 8) / 3))
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: lead), count: columns), spacing: 4) {
                    ForEach(foes.indices, id: \.self) { i in
                        enemyRow(foes[i], name: names[i], t: t, height: rowH).id(foes[i].slot + 3)
                    }
                }
                .padding(.leading, lead).padding(.trailing, 4).padding(.vertical, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
            .clipped()      // it would go on drawing into the screen's bottom safe area, below the window
            .onAppear { proxy.scrollTo(t.cur) }
            .onChange(of: t.cur) { _, cur in withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(cur) } }
        }
    }

    /// The enemies' names for the list, with A, B, C... after names that repeat.
    static func listNames(_ foes: [CompanionSnapshot.Enemy]) -> [String] {
        var seen: [String: Int] = [:]
        let counts = Dictionary(foes.map { ($0.name, 1) }, uniquingKeysWith: +)
        return foes.map { e in
            let base = e.name.isEmpty ? "#\(e.slot)" : e.name
            guard counts[e.name, default: 0] > 1 else { return base }
            let n = seen[e.name, default: 0]
            seen[e.name] = n + 1
            return "\(base) \(Character(UnicodeScalar(65 + min(n, 25))!))"
        }
    }

    /// One enemy in the tray's list: its full name, what the aimed element does, and the HP it has
    /// left (the full figures are over the battle). All on one line where the whole name fits, else
    /// the name on a line of its own; its letter shows however long the name is.
    private func enemyRow(_ e: CompanionSnapshot.Enemy, name: String, t: BattleMenuState.Target, height: CGFloat) -> some View {
        let actor = e.slot + 3
        let can = t.reach & (1 << actor) != 0
        let on = t.cur == actor
        return Button { BattleTap.target(actor: actor) } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    Text(name).font(.system(size: height < 26 ? 13 : 15, weight: .semibold)).lineLimit(1).fixedSize()
                    effectBadge(e)
                    Spacer(minLength: 4)
                    hpLeft(e, size: 12)
                }
                // the two lines' own spacing is drawn in, so both fit the tray's short rows
                VStack(alignment: .leading, spacing: height < 26 ? -3 : height < 34 ? -2 : 0) {
                    Text(name).font(.system(size: height < 26 ? 11 : height < 34 ? 13 : 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.65).truncationMode(.middle)
                    HStack(spacing: 4) {
                        hpLeft(e, size: height < 26 ? 8 : height < 34 ? 9 : 10)
                        Spacer(minLength: 2)
                        effectBadge(e, small: true, size: height < 26 ? 8 : 9)
                    }
                }
            }
            .foregroundStyle(can ? .white : Self.grey)
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .ff7Window(highlight: on ? Self.cursorTint : nil, enemy: true)
            .opacity(can ? 1 : 0.55)
            .battleCursor(on, radius: 7, hand: hand)
        }
        .buttonStyle(BattleButtonStyle())
        .disabled(!can)
    }

    private func hpLeft(_ e: CompanionSnapshot.Enemy, size: CGFloat) -> some View {
        Text("\(e.hp)")
            .font(.system(size: size, weight: .semibold).monospacedDigit())
            .foregroundStyle(CompanionPanel.soft)
            .lineLimit(1).fixedSize()
    }

    @ViewBuilder
    private func effectBadge(_ e: CompanionSnapshot.Enemy, small: Bool = false, size: CGFloat = 10) -> some View {
        if let (text, color) = Self.effect(e, pickedElem) {
            Text(text)
                .font(.system(size: size, weight: .bold))
                .lineLimit(1).fixedSize()
                .foregroundStyle(Color(white: 0.1))
                .padding(.horizontal, small ? 4 : 5).padding(.vertical, small ? 0 : 2)
                .background(RoundedRectangle(cornerRadius: small ? 4 : 5).fill(color))
        }
    }

    // the command colours of Android 2.0.30 (CompanionView.cmdColor)
    private static let smallCommand = Color(hex: 0x242C55)
    private static let defendColor = Color(hex: 0xA83232)
    private static func commandColor(_ id: Int) -> Color {
        switch id {
        case 1, 0x18, 0x19, 0x1A, 0x1B: return Color(hex: 0x2A3E9E)   // Attack, Cloud's 2x-Cut etc.
        case 2, 0x15: return Color(hex: 0x2E8A4A)                     // Magic, W-Magic
        case 3, 0x16: return Color(hex: 0x6C45C2)                     // Summon, W-Summon
        case 4, 0x17: return Color(hex: 0xC7841B)                     // Item, W-Item
        case 0xD: return Color(hex: 0x1F7FA8)                         // E.Skill
        case 5, 0x11: return Color(hex: 0x2E6E7A)                     // Steal, Mug
        case 6: return Color(hex: 0x3A6FB0)                           // Sense
        default: return Color(hex: 0x4A5578)
        }
    }

    /// A command: its colour (Limit cycling through the hues, as the game flashes it), a light
    /// border, and the game's cursor as a gold outline with the hand at the left.
    /// The command buttons' corners stop rounding more past this, however tall they grow.
    static let maxRadius: CGFloat = 16

    private func commandButton(_ label: String, color: Color, on: Bool, small: Bool = false, limit: Bool = false,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            GeometryReader { g in
                let r = min(min(g.size.width, g.size.height) * 0.22, Self.maxRadius)
                // tall buttons (a tall panel) get a little bigger words
                let grow = min(1.4, max(1, g.size.height / 56))
                TimelineView(.animation(paused: !limit)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    let fill = limit ? Color(hue: (t * 0.8).truncatingRemainder(dividingBy: 1), saturation: 0.65, brightness: 0.85) : color
                    ZStack {
                        RoundedRectangle(cornerRadius: r).fill(fill)
                        RoundedRectangle(cornerRadius: r)
                            .strokeBorder(limit ? Color.white : Color.white.opacity(0.56), lineWidth: limit ? 2.5 : 1.5)
                        Text(label)
                            .font(.system(size: (small ? 13 : 15) * grow, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.6), radius: 1, x: 0, y: 1)
                            .padding(.horizontal, 6)
                    }
                    .battleCursor(on, radius: r, hand: hand)
                }
            }
        }
        .buttonStyle(BattleButtonStyle())
    }


    // ---- lists -------------------------------------------------------------------------------

    @ViewBuilder
    private func entries(_ list: BattleMenuState.List) -> some View {
        // Magic, Summon and E.Skill have fixed places in the game: the tray shows them as the game's
        // own window does, its columns and its gaps, scrolled where it is. The game shows four rows;
        // the tray shows as many of them as can still be tapped (three on most screens). Items and
        // Limits have no such places, so they go in four columns, only the ones that can be picked.
        if wide && (menu.st == 4 || menu.st == 6 || menu.st == 7) && list.shown > 0 {
            GeometryReader { g in
                let gap: CGFloat = 4, room = g.size.height - 8 + gap      // less the margins
                let rows = max(1, min(list.shown, Int(room / (22 + gap))))
                entryGrid(list, cols: max(1, min(list.cols, 4)), packed: false,
                          rowH: min(52, room / CGFloat(rows) - gap), gap: gap, gameRows: rows)
            }
        } else {
            entryGrid(list, cols: wide ? 4 : max(1, min(list.cols, 3)), packed: wide, rowH: 32)
        }
    }

    /// `packed` leaves out the empty places; `gameRows` (the rows that fit) keeps the game's
    /// first row on top, or the first that still shows the cursor.
    private func entryGrid(_ list: BattleMenuState.List, cols: Int, packed: Bool, rowH: CGFloat, gap: CGFloat = 6,
                           gameRows: Int? = nil) -> some View {
        let asGame = gameRows != nil
        let grid = Array(repeating: GridItem(.flexible(), spacing: 6), count: cols)
        let cursor = list.cursor
        let shown = list.items.indices.filter { !packed || !list.items[$0].n.isEmpty }
        let goal = gameRows.map { (list.top + max(0, list.row - $0 + 1)) * max(1, list.cols) } ?? cursor
        let anchor: UnitPoint = asGame ? .top : .center
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: grid, spacing: gap) {
                    ForEach(shown, id: \.self) { i in
                        let e = list.items[i]
                        if e.n.isEmpty {
                            // the game's cursor goes over its empty places too
                            Color.clear.frame(height: asGame ? rowH : 36)
                                .battleCursor(asGame && i == cursor, radius: 7, hand: hand)
                                .id(i)
                        } else {
                            Button {
                                // a tap jumps straight to aiming (direct taps), so the game's cursor
                                // may never be seen on this entry: its element is kept from here
                                Self.tapHold = (menu.st, e.e)
                                pickedElem = e.e
                                Self.lastElem = e.e
                                BattleTap.entry(i, window: menu.st)
                            } label: {
                                HStack(spacing: 4) {
                                    Text(e.n).lineLimit(1).minimumScaleFactor(0.6)
                                    Spacer(minLength: 2)
                                    if !e.c.isEmpty {
                                        Text(menu.st == 5 ? "×\(e.c)" : e.c)
                                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(CompanionPanel.soft)
                                    }
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(e.g == 1 ? Self.grey : .white)
                                .padding(.horizontal, 8)
                                .frame(maxWidth: .infinity, minHeight: rowH)
                                .ff7Window(highlight: i == cursor ? Self.cursorTint : nil)
                                .battleCursor(i == cursor, radius: 7, hand: hand)
                            }
                            .buttonStyle(BattleButtonStyle())
                            .disabled(e.g == 1)
                            .id(i)
                        }
                    }
                }
                .padding(.leading, hand ? 14 : 4).padding(.trailing, 4)   // room for the cursor
            }
            .contentMargins(.vertical, 4, for: .scrollContent)      // and above and below, wherever it is scrolled
            .clipped()      // it would go on drawing into the screen's bottom safe area, below the window
            .onAppear { proxy.scrollTo(goal, anchor: anchor) }
            .onChange(of: cursor) { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(goal, anchor: anchor) } }
        }
    }

    // ---- targets -----------------------------------------------------------------------------

    private var targets: some View {
        let t = menu.tgt ?? .init()
        let foes = enemies.filter { $0.hp > 0 }
        // The side the action is meant for gets the big buttons (Android 2.0.25); the other side
        // stays small but still there to pick. With nobody on that side, the other one is normal.
        let enemiesBig = t.forEnemies || party.isEmpty, partyBig = !t.forEnemies || foes.isEmpty
        let names = Self.listNames(foes)
        // OK stays below the scrolling targets, so it can always be tapped without scrolling
        return VStack(spacing: 4) {
          ScrollView {
            VStack(spacing: 4) {
                if !foes.isEmpty {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 4), GridItem(.flexible(), spacing: 4)], spacing: 4) {
                        ForEach(foes.indices, id: \.self) { i in
                            targetCell(names[i], actor: foes[i].slot + 3, t: t, big: enemiesBig)
                        }
                    }
                }
                HStack(spacing: 4) {
                    ForEach(party.indices, id: \.self) { i in
                        targetCell(party[i].name, actor: i, t: t, big: partyBig)
                    }
                }
            }
            .padding(.leading, hand ? 14 : 4).padding(.trailing, 4).padding(.vertical, 4)   // room for the cursor
          }
          // a target covering a whole side (or everyone): the hand is already there
          // green, like the tray's OK
          Self.okButton
            .frame(height: 38)
            .padding(.leading, hand ? 14 : 4).padding(.trailing, 4).padding(.bottom, 2)
        }
    }

    private func targetCell(_ name: String, actor: Int, t: BattleMenuState.Target, big: Bool, height: CGFloat? = nil) -> some View {
        let can = t.reach & (1 << actor) != 0
        let foe = actor >= 4 ? enemies.first { $0.slot + 3 == actor } : nil
        // enemies (actors 4-9) red, the party blue, so the two sides read apart at a glance
        return cell(name, on: t.cur == actor, small: !big, tall: big, height: height, enabled: can, enemy: actor >= 4,
                    badge: foe.flatMap { Self.effect($0, pickedElem) }) {
            BattleTap.target(actor: actor)
        }
    }

    /// Keeps the elements of the entry the game's cursor is on; a command window clears them.
    /// The list a tapped entry was in, and its element: while that list is still showing, the
    /// cursor there is the game's old one and doesn't say what was picked.
    @MainActor private static var tapHold: (st: Int, e: Int)?

    private func notePick(_ m: BattleMenuState) {
        if let h = Self.tapHold {
            if m.st == h.st && m.list != nil { return }
            Self.tapHold = nil
        }
        var e = pickedElem
        if let l = m.list, l.items.indices.contains(l.cursor), !l.items[l.cursor].n.isEmpty {
            e = l.items[l.cursor].e
        } else if m.st == 1 || m.st == 3 {
            e = 0                                // the commands (Attack, Steal...) or Defend
        }
        if e != pickedElem { pickedElem = e }
        Self.lastElem = e
    }

    private static let elements = ["Fire", "Ice", "Lightning", "Earth", "Poison", "Gravity", "Water", "Wind",
                                   "Holy", "Restorative", "Cut", "Hit", "Punch", "Shoot", "Shout", "Hidden"]

    /// What the aimed elements do to an enemy, as Sense tells it (Android's elementEffect): the
    /// strongest of Absorbs, Immune, Weak ×2 and Half; nil when nothing.
    private static func effect(_ e: CompanionSnapshot.Enemy, _ mask: Int) -> (String, Color)? {
        let el = (0..<9).filter { mask & (1 << $0) != 0 }.map { elements[$0] }
        guard !el.isEmpty else { return nil }
        let soft = Color(red: 0.6, green: 0.63, blue: 0.66)
        if el.contains(where: e.absorb.contains) { return ("Absorbs", Color(red: 0.35, green: 0.82, blue: 0.48)) }
        if el.contains(where: e.void.contains) { return ("Immune", soft) }
        if el.contains(where: e.weak.contains) { return ("Weak ×2", Color(red: 1, green: 0.82, blue: 0.29)) }
        if el.contains(where: e.half.contains) { return ("Half", soft) }
        return nil
    }

    /// The Limit command (kernel command 0x14), which takes Attack's place when the gauge is full.
    private static let limitCommand = 0x14

    private var padOnly: some View {
        Text("Choose this one with the pad")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(CompanionPanel.soft)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // ---- a button ----------------------------------------------------------------------------

    private func cell(_ label: String, on: Bool, small: Bool = false, tall: Bool = false, height: CGFloat? = nil, enabled: Bool = true, enemy: Bool = false,
                      badge: (String, Color)? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(label)
                    .font(.system(size: tall ? 19 : small ? 13 : 15, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .truncationMode(.middle)    // twins keep their letter
                    .foregroundStyle(enabled ? .white : Self.grey)
                // what the aimed spell's element does to this enemy (Weak ×2, Absorbs...)
                if let (text, color) = badge {
                    Text(text)
                        .font(.system(size: tall ? 12 : 10, weight: .bold))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(Color(white: 0.1))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 5).fill(color))
                }
            }
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: height ?? (tall ? 44 : small ? 30 : 34))
                .ff7Window(highlight: on ? Self.cursorTint : nil, enemy: enemy)
                .opacity(enabled ? 1 : 0.55)
                .battleCursor(on, radius: 7, hand: hand)
        }
        .buttonStyle(BattleButtonStyle())
        .disabled(!enabled)
    }
}

private struct BattleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.3 : 0))
            }
    }
}

private extension Color {
    /// 0xRRGGBB, as Android's CompanionView writes its colours.
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// The game's cursor as Android 2.0.30 draws it: a gold outline around what it's on and, if
/// wanted, a hand bobbing at its left. The same on the commands, the lists and the targets.
private struct BattleCursor: ViewModifier {
    let on: Bool
    let radius: CGFloat
    let hand: Bool

    func body(content: Content) -> some View {
        content.overlay {
            if on {
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: radius + 3)
                        .stroke(Color(hex: 0xFFD24A), lineWidth: 3)
                        .padding(-3)
                    if hand {
                        TimelineView(.animation) { ctx in
                            Text("\u{1F449}")
                                .font(.system(size: 20))
                                .offset(x: -12 + sin(ctx.date.timeIntervalSinceReferenceDate * 1000 / 160) * 3)
                        }
                    }
                }
                .allowsHitTesting(false)
            }
        }
    }
}

private extension View {
    func battleCursor(_ on: Bool, radius: CGFloat, hand: Bool) -> some View {
        modifier(BattleCursor(on: on, radius: radius, hand: hand))
    }
}
