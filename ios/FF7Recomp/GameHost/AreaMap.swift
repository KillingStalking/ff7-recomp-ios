import SwiftUI

/// The live area map (as FF7Recomp for Android 2.0.43): a field's own map, made on the device by
/// the core (src/ffnx_port/areamap.cpp) from the field the game has just loaded; nothing about any
/// field ships with the app. The geometry comes once per field through ff7_ios_areamap_geometry
/// when the snapshot's map.rev changes:
///   {"rev":N,"id":"md1stin","name":"Platform","s":[[kind,sub,v...,"label"],...]}
/// kinds 0 floor polygon (x,z pairs), 4 exit box (x,z,w,d), 5 item (sub 0 item, 1 materia, 2 gil),
/// 6 chest, 7 save point (x,z), 8 exit line (x1,z1,x2,z2, label = where it leads), 9 wall,
/// 10 a hidden find (no model: a spot the player presses OK at), 11 something else to look at,
/// 12 a ladder's end (sub 1 it goes up from here, 2 down).
/// "lv" gives each shape's level and "levels" the levels' heights [[low, high], ...]: the walkmesh in
/// pieces that meet only by ladders or jumps. Levels at about the same height make a group; the
/// panel draws the player's group as before and the others faint (one group: a flat map).
/// The live part rides the snapshot: "map":{"rev":N,"p":[x,z,deg],"lv":L,"off":[i,...],"open":[i,...],"at":[[i,x,z,lv],...],"a":[[x,z],...]}:
/// lv the player's level, off the shapes not there now (taken, or switched off), open the ones
/// taken with the model still shown, at the items that are not where the geometry has them (a body
/// that fell elsewhere): where they are now, and that place's level.
/// Map units: x right, z up, turned so up is into the screen as the field's camera sees it.
final class AreaMapModel: @unchecked Sendable {
    static let shared = AreaMapModel()

    struct Mark {
        let kind: Int, sub: Int, index: Int
        var x: CGFloat, z: CGFloat
        let w: CGFloat, d: CGFloat
        let label: String
        /// its level's group, -1 none
        var group = -1
    }

    private(set) var rev = 0
    private(set) var name = ""
    private(set) var marks: [Mark] = []
    /// levels: groups of them at about the same height, each with its floor, walls and middle height
    private(set) var groups = 1
    private(set) var floors: [Path] = [], wallsOf: [Path] = []
    private(set) var groupMid: [CGFloat] = [0]
    private var levelGroup: [Int] = []
    /// The group of a level (the snapshot's map.lv), -1 when not known.
    func groupOf(_ level: Int) -> Int { level >= 0 && level < levelGroup.count ? levelGroup[level] : -1 }
    /// Whether group g is above (1), below (-1) or with (0) group `of`.
    func above(_ g: Int, _ of: Int) -> Int {
        guard g >= 0, of >= 0, g != of, g < groupMid.count, of < groupMid.count else { return 0 }
        return groupMid[g] > groupMid[of] ? 1 : -1
    }
    private(set) var bounds = CGRect(x: -500, y: -500, width: 1000, height: 1000)
    private(set) var loadedAt = Date.distantPast
    /// field or world: what the menu was opened from (the menu shows the field's map)
    private(set) var lastPlay = ""
    /// what was last written to the event log about a map that didn't come through (once each)
    private var lastProblem = ""

    // drawing state, eased frame to frame (main thread, from the view)
    var framedRev = 0
    var frame = CGRect.null
    var player = CGPoint.zero, playerDeg: CGFloat = 0, playerSeen = false
    var lastDraw: Date?
    var trail: [CGPoint] = []
    var lastCrumb = Date.distantPast
    /// the player's group, kept while the menu is open (its snapshots have no live map part)
    var meGroup = -1, meRev = 0
    /// The field's last taken/switched-off and opened shapes: the menu's snapshots have no live
    /// map part, and without these everything taken would show again there.
    private(set) var off: Set<Int> = [], open: Set<Int> = []
    /// Items that have moved from their place in the geometry: [index, x, z, level].
    private(set) var at: [[Int]] = []
    /// A mark where it is now.
    func placed(_ e: Mark) -> Mark {
        guard let a = at.first(where: { $0.count >= 4 && $0[0] == e.index }) else { return e }
        var k = e
        k.x = CGFloat(a[1]); k.z = CGFloat(a[2]); k.group = groupOf(a[3])
        return k
    }

    /// Every snapshot: a new field's geometry when the revision changed.
    func note(_ s: CompanionSnapshot) {
        if s.mode == "field" || s.mode == "world" { lastPlay = s.mode }
        if let m = s.map, m.rev != rev, m.rev > 0 { load(m.rev) }
        if let m = s.map, m.rev == rev { off = Set(m.off ?? []); open = Set(m.open ?? []); at = m.at ?? [] }
        if s.mode == "field" && s.map == nil { problem("no live map part in field \(s.loc)") }
    }

    private func problem(_ what: String) {
        guard what != lastProblem else { return }
        lastProblem = what
        EventLog.write("[areamap] \(what)")
    }

    /// True when the panel shows the area map: in a field, and in the menu opened from one.
    func shows(_ s: CompanionSnapshot) -> Bool {
        guard rev > 0 else { return false }
        return s.mode == "field" ? s.map != nil : (s.mode == "menu" && lastPlay == "field")
    }

    private func load(_ want: Int) {
        var buf = [CChar](repeating: 0, count: 1 << 17)
        var n = ff7_ios_areamap_geometry(&buf, Int32(buf.count))
        if n < 0 {
            buf = [CChar](repeating: 0, count: Int(-n) + 1024)
            n = ff7_ios_areamap_geometry(&buf, Int32(buf.count))
        }
        guard n > 0 else { problem("map \(want): no geometry (\(n))"); return }
        // read as UTF-8 leniently: a name in the game's own text encoding would otherwise make
        // the whole map unreadable (the panel then shows the world map)
        let raw = Data(bytes: buf, count: Int(n))
        let text = String(decoding: raw, as: UTF8.self)
        let g: [String: Any]
        do {
            guard let o = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
                problem("map \(want): geometry isn't an object"); return
            }
            g = o
        } catch {
            problem("map \(want): geometry didn't parse (\(n) bytes, \(String(data: raw, encoding: .utf8) == nil ? "not UTF-8" : "UTF-8")): \(error.localizedDescription) \(text.prefix(300))")
            return
        }
        guard let r = g["rev"] as? Int, r > 0 else { problem("map \(want): geometry without a revision"); return }
        rev = r
        off = []; open = []; at = []
        name = g["name"] as? String ?? ""
        EventLog.write("[areamap] map \(r): \(name), \((g["s"] as? [Any])?.count ?? 0) shapes")
        lastProblem = ""
        // levels into groups: height ranges that overlap (with 120 units to spare) are one group
        let ranges: [(CGFloat, CGFloat)] = ((g["levels"] as? [Any]) ?? []).map { r in
            let a = (r as? [Any])?.compactMap { ($0 as? NSNumber).map { CGFloat($0.doubleValue) } } ?? []
            return a.count >= 2 ? (a[0], a[1]) : (0, 0)
        }
        let lvOf = (g["lv"] as? [Any])?.map { ($0 as? Int) ?? -1 } ?? []
        let nl = ranges.count
        var grp = Array(0..<nl)
        var changed = true
        while changed {
            changed = false
            for i in 0..<nl { for j in 0..<nl where grp[i] != grp[j] && ranges[i].0 - 120 <= ranges[j].1 && ranges[j].0 - 120 <= ranges[i].1 {
                let a = min(grp[i], grp[j]), b = max(grp[i], grp[j])
                for k in 0..<nl where grp[k] == b { grp[k] = a }
                changed = true
            } }
        }
        var number: [Int: Int] = [:]
        for i in 0..<nl { if number[grp[i]] == nil { number[grp[i]] = number.count }; grp[i] = number[grp[i]]! }
        let groups = max(1, number.count)
        var lo = [CGFloat](repeating: .greatestFiniteMagnitude, count: groups), hi = [CGFloat](repeating: -.greatestFiniteMagnitude, count: groups)
        for i in 0..<nl { lo[grp[i]] = min(lo[grp[i]], ranges[i].0); hi[grp[i]] = max(hi[grp[i]], ranges[i].1) }
        let mid = nl > 0 ? (0..<groups).map { (lo[$0] + hi[$0]) / 2 } : [CGFloat](repeating: 0, count: groups)
        var floors = [Path](repeating: Path(), count: groups), wallsOf = floors

        var marks: [Mark] = []
        var x0 = CGFloat.greatestFiniteMagnitude, z0 = x0, x1 = -x0, z1 = -x0
        for (i, any) in ((g["s"] as? [Any]) ?? []).enumerated() {
            guard let e = any as? [Any], e.count >= 2 else { continue }
            let kind = (e[0] as? Int) ?? -1, sub = (e[1] as? Int) ?? 0
            let label = e.last as? String ?? ""
            let v = e.dropFirst(2).compactMap { ($0 as? NSNumber).map { CGFloat($0.doubleValue) } }
            let lv = i < lvOf.count ? lvOf[i] : -1, gr = lv >= 0 && lv < nl ? grp[lv] : -1
            if kind == 0 && v.count >= 6 {
                for j in stride(from: 0, to: v.count - 1, by: 2) {
                    let p = CGPoint(x: v[j], y: v[j + 1])
                    if j == 0 { floors[max(0, gr)].move(to: p) } else { floors[max(0, gr)].addLine(to: p) }
                    x0 = min(x0, p.x); x1 = max(x1, p.x); z0 = min(z0, p.y); z1 = max(z1, p.y)
                }
                floors[max(0, gr)].closeSubpath()
            } else if kind == 9 && v.count >= 4 {
                wallsOf[max(0, gr)].move(to: CGPoint(x: v[0], y: v[1]))
                wallsOf[max(0, gr)].addLine(to: CGPoint(x: v[2], y: v[3]))
            } else if v.count >= 4 {
                var mk = Mark(kind: kind, sub: sub, index: i, x: v[0], z: v[1], w: v[2], d: v[3], label: label)
                mk.group = gr
                marks.append(mk)
            }
        }
        if groups > 1 { EventLog.write("[areamap] map \(r): \(nl) levels in \(groups) height groups, \(marks.filter { $0.kind == 12 }.count) ladder ends") }
        if x0 > x1 { x0 = -500; x1 = 500; z0 = -500; z1 = 500 }
        // exits just off the walkmesh still in view
        for m in marks {
            if m.kind == 4 { x0 = min(x0, m.x); x1 = max(x1, m.x + m.w); z0 = min(z0, m.z); z1 = max(z1, m.z + m.d) }
            else if m.kind == 8 { x0 = min(x0, m.x, m.w); x1 = max(x1, m.x, m.w); z0 = min(z0, m.z, m.d); z1 = max(z1, m.z, m.d) }
        }
        self.floors = floors; self.wallsOf = wallsOf; self.marks = marks
        self.groups = groups; self.groupMid = mid; self.levelGroup = grp
        bounds = CGRect(x: x0, y: z0, width: x1 - x0, height: z1 - z0)
        loadedAt = Date()
    }
}

/// The area map on the status panel: the floor and walls, exits labelled with where they lead,
/// items, materia, gil and save points, the other people, and the player with facing and a
/// breadcrumb trail. It eases between areas and names the area on entry.
struct PanelAreaMap: View {
    let state: CompanionSnapshot
    private let model = AreaMapModel.shared

    private static let gold = Color(red: 0.96, green: 0.78, blue: 0.29)
    private static let ink = Color(red: 0.06, green: 0.09, blue: 0.19)
    private static let u: CGFloat = 0.45   // Android's units to points

    var body: some View {
        VStack(spacing: 4) {
            TimelineView(.animation) { tl in
                Canvas { ctx, size in draw(&ctx, size, tl.date) }
            }
            key
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var key: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) { Circle().fill(Color(red: 0.88, green: 0.16, blue: 0.16)).frame(width: 9, height: 9); Text("You") }
            HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(Self.gold).frame(width: 10, height: 6); Text("Exit") }
            HStack(spacing: 4) { Text("▣").foregroundStyle(Color(red: 0.75, green: 0.47, blue: 0.2)); Text("Item") }
            HStack(spacing: 4) { Circle().fill(Color(red: 0.25, green: 0.7, blue: 0.3)).frame(width: 9, height: 9); Text("Materia") }
            HStack(spacing: 4) { Text("◆").foregroundStyle(Color(red: 0.55, green: 0.85, blue: 1)); Text("Save") }
            if model.groups > 1 && model.marks.contains(where: { $0.kind == 12 }) {
                HStack(spacing: 4) { Text("☰").foregroundStyle(Self.gold); Text("Ladder") }
            }
            if model.marks.contains(where: { $0.kind == 10 && !model.off.contains($0.index) }) {
                HStack(spacing: 4) { Circle().fill(Self.gold).frame(width: 8, height: 8).shadow(color: Self.gold, radius: 3); Text("Hidden") }
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: 11, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 4)
    }

    private func draw(_ c: inout GraphicsContext, _ size: CGSize, _ now: Date) {
        let u = Self.u
        let m = model
        let dt = CGFloat(min(0.1, max(0.0, now.timeIntervalSince(m.lastDraw ?? now.addingTimeInterval(-0.016)))))
        m.lastDraw = now
        let T = CGFloat(now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1_000_000))
        let live = state.map?.rev == m.rev ? state.map : nil

        // a new area: the framing eases over from the last one, the trail starts again
        var want = m.bounds
        want = want.insetBy(dx: -(max(want.width, 600) * 0.06 + 60), dy: -(max(want.height, 600) * 0.06 + 60))
        if m.framedRev != m.rev {
            if m.framedRev == 0 || m.frame.isNull { m.frame = want }
            m.framedRev = m.rev
            m.trail = []
            m.playerSeen = false
        }
        let v = CGRect(origin: .zero, size: size)
        let k = min(1, dt * 3.5)
        m.frame = CGRect(x: m.frame.minX + (want.minX - m.frame.minX) * k, y: m.frame.minY + (want.minY - m.frame.minY) * k,
                         width: m.frame.width + (want.width - m.frame.width) * k, height: m.frame.height + (want.height - m.frame.height) * k)
        let sc = min(v.width / max(1, m.frame.width), v.height / max(1, m.frame.height))
        let ox = v.midX - m.frame.midX * sc, oz = v.midY + m.frame.midY * sc
        func pt(_ x: CGFloat, _ z: CGFloat) -> CGPoint { CGPoint(x: ox + x * sc, y: oz - z * sc) }
        let fade = min(1, CGFloat(now.timeIntervalSince(m.loadedAt)) / 0.45)
        // the height group the player is on (levels: see AreaMapModel); kept while the menu is open
        if let live, live.p != nil, let lv = live.lv { m.meGroup = m.groupOf(lv); m.meRev = m.rev }
        else if m.meRev != m.rev { m.meGroup = -1 }
        let me = m.groups > 1 ? m.meGroup : -1
        func elsewhere(_ e: AreaMapModel.Mark) -> Bool { me >= 0 && e.group >= 0 && e.group != me }
        if let p = live?.p, p.count >= 3 {
            let x = CGFloat(p[0]), z = CGFloat(p[1]), d = CGFloat(p[2])
            if !m.playerSeen { m.player = CGPoint(x: x, y: z); m.playerDeg = d; m.playerSeen = true }
            let pk = min(1, dt * 12)
            m.player.x += (x - m.player.x) * pk; m.player.y += (z - m.player.y) * pk
            let dd = ((d - m.playerDeg).truncatingRemainder(dividingBy: 360) + 540).truncatingRemainder(dividingBy: 360) - 180
            m.playerDeg = (m.playerDeg + dd * min(1, dt * 14) + 360).truncatingRemainder(dividingBy: 360)
        }

        // a faint grid, in map units
        let step = 250 * sc
        if step > 18 * u {
            var grid = Path()
            var gx = ox + (floor((v.minX - ox) / step)) * step
            while gx < v.maxX { grid.addRect(CGRect(x: gx, y: v.minY, width: 1, height: v.height)); gx += step }
            var gy = oz + (floor((v.minY - oz) / step)) * step
            while gy < v.maxY { grid.addRect(CGRect(x: v.minX, y: gy, width: v.width, height: 1)); gy += step }
            c.fill(grid, with: .color(.white.opacity(0.06)))
        }
        // floor and walls
        let t = CGAffineTransform(translationX: ox, y: oz).scaledBy(x: sc, y: -sc)
        // levels: floors above and below yours faint and under it, yours as always
        for pass in 0..<2 {
            for g in m.floors.indices {
                let mine = me < 0 || g == me
                guard mine == (pass == 1) else { continue }
                let lk: CGFloat = mine ? 1 : 0.38
                let floorPath = m.floors[g].applying(t)
                c.fill(floorPath, with: .color(Color(red: 70 / 255 * lk, green: 120 / 255 * lk, blue: 220 / 255 * lk).opacity(0.47 * fade * (mine ? 1 : 0.7))))
                c.stroke(floorPath, with: .color(Color(red: 160 / 255, green: 200 / 255, blue: 1).opacity(0.16 * fade * lk)), lineWidth: 0.5)
                c.stroke(m.wallsOf[g].applying(t), with: .color(Color(red: 220 / 255, green: 220 / 255, blue: 240 / 255).opacity(0.9 * fade * (mine ? 1 : 0.35))),
                         style: StrokeStyle(lineWidth: (mine ? 3.2 : 2) * u, lineCap: .round))
            }
        }

        // the trail
        if m.playerSeen {
            if now.timeIntervalSince(m.lastCrumb) > 0.22 {
                m.lastCrumb = now
                if m.trail.last.map({ hypot($0.x - m.player.x, $0.y - m.player.y) > 40 }) ?? true {
                    m.trail.append(m.player)
                    if m.trail.count > 48 { m.trail.removeFirst() }
                }
            }
            for (i, p) in m.trail.enumerated() {
                let a = (30 + 140 * CGFloat(i) / CGFloat(max(1, m.trail.count))) / 255
                let q = pt(p.x, p.y)
                c.fill(Path(ellipseIn: CGRect(x: q.x - 3.5 * u, y: q.y - 3.5 * u, width: 7 * u, height: 7 * u)), with: .color(Self.gold.opacity(a)))
            }
        }
        // the other characters
        for a in live?.a ?? [] where a.count >= 2 {
            let q = pt(CGFloat(a[0]), CGFloat(a[1]))
            c.fill(Path(ellipseIn: CGRect(x: q.x - 8 * u, y: q.y - 8 * u, width: 16 * u, height: 16 * u)), with: .color(Color(red: 0.04, green: 0.1, blue: 0.31)))
            c.fill(Path(ellipseIn: CGRect(x: q.x - 6 * u, y: q.y - 6 * u, width: 12 * u, height: 12 * u)), with: .color(Color(red: 0.72, green: 0.78, blue: 0.91)))
        }
        // the name banner's place once settled: exit labels keep out of it
        var nm = state.loc
        if nm.hasPrefix("Menu - ") { nm = String(nm.dropFirst(7)) }
        if nm.isEmpty { nm = m.name }
        let nameFont = Font.system(size: 13, weight: .bold)
        let nameText = c.resolve(Text(nm).font(nameFont))
        let nameSize = nameText.measure(in: CGSize(width: v.width, height: 40))
        var placed: [CGRect] = []
        let banner = nm.isEmpty ? CGRect.null : CGRect(x: v.minX + 3, y: v.minY + 2, width: nameSize.width + 14, height: nameSize.height + 10)
        if !banner.isNull { placed.append(banner) }

        // exits: gold gates that breathe, with where they lead (labels kept apart)
        let br = 0.6 + 0.4 * sin(T * 2.6)
        for e in m.marks where e.kind == 4 || e.kind == 8 {
            var b: CGRect
            if e.kind == 8 {
                let a = pt(e.x, e.z), z = pt(e.w, e.d)
                var line = Path(); line.move(to: a); line.addLine(to: z)
                c.stroke(line, with: .color(Self.gold.opacity(0.35 * br * fade)), style: StrokeStyle(lineWidth: 22 * u, lineCap: .round))
                c.stroke(line, with: .color(Self.gold.opacity(0.94 * fade)), style: StrokeStyle(lineWidth: 9 * u, lineCap: .round))
                b = CGRect(x: min(a.x, z.x), y: min(a.y, z.y), width: abs(a.x - z.x), height: abs(a.y - z.y))
                if b.width < 10 * u { b = b.insetBy(dx: (b.width - 10 * u) / 2, dy: 0) }
                if b.height < 10 * u { b = b.insetBy(dx: 0, dy: (b.height - 10 * u) / 2) }
            } else {
                let tl = pt(e.x, e.z + e.d)
                b = CGRect(x: tl.x, y: tl.y, width: e.w * sc, height: e.d * sc)
                let minS = 12 * u
                if b.width < minS { b = b.insetBy(dx: (b.width - minS) / 2, dy: 0) }
                if b.height < minS { b = b.insetBy(dx: 0, dy: (b.height - minS) / 2) }
                c.fill(Path(roundedRect: b.insetBy(dx: -7 * u, dy: -7 * u), cornerRadius: 9 * u), with: .color(Self.gold.opacity(0.35 * br * fade)))
                c.fill(Path(roundedRect: b, cornerRadius: 5 * u), with: .color(Self.gold.opacity(0.94 * fade)))
            }
            let way = me < 0 ? 0 : m.above(e.group, me)      // up a level, or down
            guard !e.label.isEmpty else {
                if way != 0 { drawStep(&c, CGPoint(x: b.midX, y: b.minY - 14 * u), u, way > 0) }
                continue
            }
            let lab = c.resolve(Text("→ " + e.label).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(red: 1, green: 0.9, blue: 0.63)))
            var ls = lab.measure(in: CGSize(width: v.width, height: 30))
            let stepW: CGFloat = way != 0 ? 11 : 0
            ls.width += stepW
            let lx = max(v.minX + 3, min(v.maxX - ls.width - 3, b.midX - ls.width / 2))
            var lr = CGRect(x: lx - 4, y: b.minY - 6 - ls.height, width: ls.width + 8, height: ls.height + 4)
            // above the exit, else below it, else nudged down past what is in the way
            if lr.minY < v.minY + 2 || placed.contains(where: { $0.intersects(lr) }) { lr.origin.y = b.maxY + 6 }
            var tries = 0
            while tries < 6 && placed.contains(where: { $0.intersects(lr) }) { lr.origin.y += ls.height + 6; tries += 1 }
            if !banner.isNull && lr.intersects(banner) { lr.origin.x = min(v.maxX - lr.width - 3, banner.maxX + 6) }
            placed.append(lr)
            c.fill(Path(roundedRect: lr, cornerRadius: 4), with: .color(Self.ink.opacity(0.7)))
            if way != 0 { drawStep(&c, CGPoint(x: lr.minX + 4 + 4, y: lr.midY), u, way > 0) }
            c.draw(lab, at: CGPoint(x: lr.minX + 4 + stepW, y: lr.midY), anchor: .leading)
        }
        // what is not there now (taken, or not to be had yet), and what was already opened
        let off = live.map { Set($0.off ?? []) } ?? m.off, open = live.map { Set($0.open ?? []) } ?? m.open
        // things to look at: small pale dots
        for e in m.marks where e.kind == 11 && !off.contains(e.index) {
            let q = pt(e.x, e.z), fa = elsewhere(e) ? fade * 0.4 : fade
            c.fill(Path(ellipseIn: CGRect(x: q.x - 6.5 * u, y: q.y - 6.5 * u, width: 13 * u, height: 13 * u)),
                   with: .color(Color(red: 26 / 255, green: 32 / 255, blue: 56 / 255).opacity(fa)))
            c.fill(Path(ellipseIn: CGRect(x: q.x - 4.5 * u, y: q.y - 4.5 * u, width: 9 * u, height: 9 * u)),
                   with: .color(Color(red: 232 / 255, green: 238 / 255, blue: 1).opacity(0.9 * fa)))
        }
        // items, hidden finds, save points and ladders: marks only, no names; faint on another level
        for mark in m.marks where (5...7).contains(mark.kind) || mark.kind == 10 || mark.kind == 12 {
            guard !off.contains(mark.index) else { continue }
            let e = m.placed(mark)
            let q = pt(e.x, e.z), away = elsewhere(e), fa = away ? fade * 0.4 : fade
            if e.kind == 12 { if !away && m.groups > 1 { drawLadder(&c, q, u, e.sub, fa) } }
            else if e.kind == 7 { drawSave(&c, q, u, T, fa) }
            else if e.kind == 10 { drawFind(&c, q, u, T + CGFloat(e.index), fa) }
            else if open.contains(e.index) { drawOpened(&c, q, u, fa) }
            else { drawItem(&c, q, u, e.kind == 6 ? 0 : e.sub, fa) }
        }
        // the player: facing cone, pulsing ring, arrow
        if m.playerSeen {
            let q = pt(m.player.x, m.player.y)
            let a = m.playerDeg * .pi / 180
            let fx = sin(a), fz = cos(a)          // 0 = up on the map, clockwise
            let cone = 90 * u
            var wedge = Path()
            wedge.move(to: q)
            for j in -8...8 {
                let aa = a + CGFloat(j) * 4 * .pi / 180
                wedge.addLine(to: CGPoint(x: q.x + sin(aa) * cone, y: q.y - cos(aa) * cone))
            }
            wedge.closeSubpath()
            c.fill(wedge, with: .radialGradient(Gradient(colors: [Self.gold.opacity(0.44), Self.gold.opacity(0)]), center: q, startRadius: 0, endRadius: cone))
            let ph = (T * 0.9).truncatingRemainder(dividingBy: 1)
            let rr = (13 + 30 * ph) * u
            c.stroke(Path(ellipseIn: CGRect(x: q.x - rr, y: q.y - rr, width: 2 * rr, height: 2 * rr)), with: .color(Self.gold.opacity(1 - ph)), lineWidth: 3 * u)
            c.fill(Path(ellipseIn: CGRect(x: q.x - 12 * u, y: q.y - 12 * u, width: 24 * u, height: 24 * u)), with: .color(.white))
            c.fill(Path(ellipseIn: CGRect(x: q.x - 8.5 * u, y: q.y - 8.5 * u, width: 17 * u, height: 17 * u)), with: .color(Color(red: 0.88, green: 0.16, blue: 0.16)))
            var arrow = Path()
            arrow.move(to: CGPoint(x: q.x + fx * 24 * u, y: q.y - fz * 24 * u))
            arrow.addLine(to: CGPoint(x: q.x - fz * 8 * u + fx * 11 * u, y: q.y - fx * 8 * u - fz * 11 * u))
            arrow.addLine(to: CGPoint(x: q.x + fz * 8 * u + fx * 11 * u, y: q.y + fx * 8 * u - fz * 11 * u))
            arrow.closeSubpath()
            c.fill(arrow, with: .color(.white))
        }
        // the area's name: big on entry, then it settles in the corner
        if !nm.isEmpty {
            let age = CGFloat(now.timeIntervalSince(m.loadedAt))
            let big = age < 2.2 ? 1 : max(0, 1 - (age - 2.2) / 0.5)
            let slide = min(1, age / 0.35)
            let text = c.resolve(Text(nm).font(.system(size: 13 + 7 * big, weight: .bold)).foregroundStyle(.white.opacity(slide)))
            let s = text.measure(in: CGSize(width: v.width, height: 60))
            let r = CGRect(x: v.minX + 3, y: v.minY + 2 - (1 - slide) * 14, width: s.width + 14, height: s.height + 10)
            c.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(Color(red: 10 / 255, green: 16 / 255, blue: 40 / 255).opacity(0.82 * slide)))
            c.stroke(Path(roundedRect: r, cornerRadius: 6), with: .color(Self.gold.opacity(0.63 * slide)), lineWidth: 1)
            c.draw(text, at: CGPoint(x: r.minX + 7, y: r.midY), anchor: .leading)
        }
    }

    /// A small yellow arrowhead: up a level (or down).
    private func drawStep(_ c: inout GraphicsContext, _ q: CGPoint, _ u: CGFloat, _ up: Bool) {
        let h = (up ? -7 : 7) * u
        var p = Path()
        p.move(to: CGPoint(x: q.x, y: q.y + h))
        p.addLine(to: CGPoint(x: q.x + 8 * u, y: q.y - h))
        p.addLine(to: CGPoint(x: q.x - 8 * u, y: q.y - h))
        p.closeSubpath()
        c.fill(p, with: .color(Color(red: 1, green: 232 / 255, blue: 90 / 255)))
        c.stroke(p, with: .color(Color(red: 40 / 255, green: 28 / 255, blue: 0)), lineWidth: 1.5 * u)
    }

    /// A ladder's end: gold rails and rungs, with the way it goes (sub 1 up, 2 down).
    private func drawLadder(_ c: inout GraphicsContext, _ q: CGPoint, _ u: CGFloat, _ way: Int, _ alpha: CGFloat) {
        c.fill(Path(roundedRect: CGRect(x: q.x - 10 * u, y: q.y - 14 * u, width: 20 * u, height: 28 * u), cornerRadius: 4 * u),
               with: .color(Color(red: 60 / 255, green: 40 / 255, blue: 8 / 255).opacity(alpha)))
        var gold = Path()
        gold.addRect(CGRect(x: q.x - 7 * u, y: q.y - 12 * u, width: 3 * u, height: 24 * u))
        gold.addRect(CGRect(x: q.x + 4 * u, y: q.y - 12 * u, width: 3 * u, height: 24 * u))
        for k in -1...2 { gold.addRect(CGRect(x: q.x - 5 * u, y: q.y + CGFloat(k * 7 - 4) * u, width: 10 * u, height: 2 * u)) }
        c.fill(gold, with: .color(Self.gold.opacity(alpha)))
        if way != 0 { drawStep(&c, CGPoint(x: q.x, y: way == 1 ? q.y - 24 * u : q.y + 24 * u), u, way == 1) }
    }

    /// An item on the map: a chest (item), a green orb (materia), a coin (gil).
    private func drawItem(_ c: inout GraphicsContext, _ q: CGPoint, _ u: CGFloat, _ sub: Int, _ alpha: CGFloat) {
        func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)) }
        if sub == 1 {
            c.fill(circle(11 * u), with: .color(Color(red: 10 / 255, green: 30 / 255, blue: 14 / 255).opacity(alpha)))
            c.fill(circle(9 * u), with: .radialGradient(Gradient(colors: [Color(red: 200 / 255, green: 1, blue: 190 / 255).opacity(alpha),
                                                                         Color(red: 40 / 255, green: 170 / 255, blue: 70 / 255).opacity(alpha)]),
                                                       center: CGPoint(x: q.x - 3 * u, y: q.y - 3 * u), startRadius: 0, endRadius: 11 * u))
        } else if sub == 2 {
            c.fill(circle(11 * u), with: .color(Color(red: 60 / 255, green: 40 / 255, blue: 0).opacity(alpha)))
            c.fill(circle(9 * u), with: .color(Self.gold.opacity(alpha)))
            c.draw(Text("G").font(.system(size: 8, weight: .heavy)).foregroundStyle(Color(red: 90 / 255, green: 60 / 255, blue: 0).opacity(alpha)), at: q)
        } else {
            let r = CGRect(x: q.x - 11 * u, y: q.y - 9 * u, width: 22 * u, height: 18 * u)
            c.fill(Path(roundedRect: r, cornerRadius: 4 * u), with: .color(Color(red: 40 / 255, green: 20 / 255, blue: 6 / 255).opacity(alpha)))
            c.fill(Path(roundedRect: r.insetBy(dx: 2 * u, dy: 2 * u), cornerRadius: 3 * u), with: .color(Color(red: 190 / 255, green: 120 / 255, blue: 50 / 255).opacity(alpha)))
            c.fill(Path(CGRect(x: q.x - 9 * u, y: q.y - 2 * u, width: 18 * u, height: 3 * u)), with: .color(Self.gold.opacity(alpha)))
            c.fill(Path(CGRect(x: q.x - 2 * u, y: q.y - 3 * u, width: 4 * u, height: 6 * u)), with: .color(Self.gold.opacity(alpha)))
        }
    }

    /// Something hidden to pick up: a gold dot with a slow glow.
    private func drawFind(_ c: inout GraphicsContext, _ q: CGPoint, _ u: CGFloat, _ T: CGFloat, _ alpha: CGFloat) {
        func circle(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)) }
        let ph = 0.5 + 0.5 * sin(T * 3)
        c.fill(circle((11 + 6 * ph) * u), with: .color(Self.gold.opacity((40 + 50 * ph) / 255 * alpha)))
        c.fill(circle(9 * u), with: .color(Color(red: 32 / 255, green: 24 / 255, blue: 16 / 255).opacity(alpha)))
        c.fill(circle(7 * u), with: .color(Self.gold.opacity(alpha)))
    }

    /// A chest (or whatever held the item) already emptied: its outline.
    private func drawOpened(_ c: inout GraphicsContext, _ q: CGPoint, _ u: CGFloat, _ alpha: CGFloat) {
        let color = Color(red: 200 / 255, green: 154 / 255, blue: 96 / 255).opacity(150 / 255 * alpha)
        c.stroke(Path(roundedRect: CGRect(x: q.x - 13 * u, y: q.y - 10 * u, width: 26 * u, height: 20 * u), cornerRadius: 4 * u),
                 with: .color(color), lineWidth: 2.5 * u)
        var lid = Path(); lid.move(to: CGPoint(x: q.x - 13 * u, y: q.y - 3 * u)); lid.addLine(to: CGPoint(x: q.x + 13 * u, y: q.y - 3 * u))
        c.stroke(lid, with: .color(color), lineWidth: 2.5 * u)
    }

    /// A save point: a turning crystal in the save point's colours.
    private func drawSave(_ c: inout GraphicsContext, _ q: CGPoint, _ u: CGFloat, _ T: CGFloat, _ alpha: CGFloat) {
        let glow = 0.5 + 0.5 * sin(T * 3)
        let gr = (16 + 4 * glow) * u
        c.fill(Path(ellipseIn: CGRect(x: q.x - gr, y: q.y - gr, width: 2 * gr, height: 2 * gr)),
               with: .color(Color(red: 120 / 255, green: 220 / 255, blue: 1).opacity(alpha * (0.25 + 0.25 * glow))))
        let w = 9 * u * (0.55 + 0.45 * abs(cos(T * 1.6))), h = 14 * u
        var gem = Path()
        gem.move(to: CGPoint(x: q.x, y: q.y - h)); gem.addLine(to: CGPoint(x: q.x + w, y: q.y))
        gem.addLine(to: CGPoint(x: q.x, y: q.y + h)); gem.addLine(to: CGPoint(x: q.x - w, y: q.y)); gem.closeSubpath()
        c.fill(gem, with: .linearGradient(Gradient(colors: [Color(red: 1, green: 120 / 255, blue: 200 / 255).opacity(alpha),
                                                           Color(red: 120 / 255, green: 220 / 255, blue: 1).opacity(alpha),
                                                           Color(red: 160 / 255, green: 1, blue: 160 / 255).opacity(alpha)]),
                                         startPoint: CGPoint(x: q.x - w, y: q.y - h), endPoint: CGPoint(x: q.x + w, y: q.y + h)))
        c.stroke(gem, with: .color(.white.opacity(alpha)), lineWidth: 1.5 * u)
    }
}
