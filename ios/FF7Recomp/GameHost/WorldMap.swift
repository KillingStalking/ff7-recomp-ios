import SwiftUI
import UIKit

/// The world map picture for the status panel's Map tab (as FF7Recomp for Android 0.1.22, 1.1.0),
/// made on the device from the player's own game files; nothing from the game ships with the app.
///
/// First choice is the game's own map picture (data/wm/world_us.lgp, midlmap.tex: what Select
/// shows on the world map). Without it the map is drawn from data/wm/wm0.map: the world as 9 x 7
/// blocks of 4 x 4 LZS-compressed meshes whose triangles each carry a walkmap type (grass, sea,
/// mountain...). Seen from above and coloured by that type, they make the map; the drawing is
/// kept in Caches.
///
/// World coordinates: x 0..worldW east, z 0..worldH south (a mesh is 8192 units, a block 4).
@MainActor
final class WorldMap: ObservableObject {
    static let shared = WorldMap()
    nonisolated static let worldW = 9 * 4 * 8192, worldH = 7 * 4 * 8192

    @Published private(set) var image: UIImage?
    /// The map drawn from the world mesh (32 px a mesh): the close-up's picture, sharper than
    /// the game's own 216 x 168 one.
    @Published private(set) var sharp: UIImage?
    @Published private(set) var missing = false
    private var asked = false

    /// Loads the picture once, off the main thread.
    func load() {
        guard !asked else { return }
        asked = true
        let game = AppPaths.standard.game
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        Task.detached(priority: .utility) {
            let drawn = WorldMap.drawn(game: game, cache: cache)
            let img = WorldMap.fromGame(game) ?? drawn
            await MainActor.run {
                self.image = img
                self.sharp = drawn
                self.missing = img == nil
            }
        }
    }

    // ---- the game's picture ----------------------------------------------------------------

    /// The map in midlmap.tex: the top-left 216 x 168 of 256 x 256, the same 9 x 7 blocks.
    nonisolated private static func fromGame(_ game: URL) -> UIImage? {
        for lang in ["us", "fr", "gm", "sp"] {
            let lgp = game.appendingPathComponent("data/wm/world_\(lang).lgp")
            if let img = tex(lgp, name: "midlmap.tex", w: 216, h: 168) { return img }
        }
        return nil
    }

    /// A .tex file of an LGP archive, its top-left w x h; nil when it is not there.
    nonisolated static func tex(_ lgp: URL, name: String, w maxW: Int, h maxH: Int) -> UIImage? {
        guard let f = try? FileHandle(forReadingFrom: lgp) else { return nil }
        defer { try? f.close() }
        func read(_ off: UInt64, _ n: Int) -> Data? {
            guard (try? f.seek(toOffset: off)) != nil, let d = try? f.read(upToCount: n), d.count == n else { return nil }
            return d
        }
        guard let head = read(0, 16) else { return nil }
        let count = Int(head.le32(12))
        guard count > 0, count < 100_000, let toc = read(16, count * 27) else { return nil }
        for i in 0..<count {
            let entry = toc.subdata(in: i * 27 ..< i * 27 + 20)
            let n = String(decoding: entry.prefix { $0 != 0 }, as: UTF8.self)
            guard n.caseInsensitiveCompare(name) == .orderedSame else { continue }
            let off = UInt64(toc.le32(i * 27 + 20))
            guard let sz = read(off + 20, 4) else { return nil }
            let size = Int(sz.le32(0))
            guard size >= 0xEC, size <= 4 << 20, let t = read(off + 24, size) else { return nil }
            return decode(t, maxW: maxW, maxH: maxH)
        }
        return nil
    }

    /// An 8-bit paletted .tex.
    nonisolated private static func decode(_ t: Data, maxW: Int, maxH: Int) -> UIImage? {
        let w = Int(t.le32(0x3C)), h = Int(t.le32(0x40)), pal = Int(t.le32(0x58))
        guard w > 0, h > 0, w <= 1024, h <= 1024, pal > 0, pal <= 256 else { return nil }
        let px = 0xEC + pal * 4
        guard t.count >= px + w * h else { return nil }
        let cw = min(maxW, w), ch = min(maxH, h)
        var rgba = [UInt8](repeating: 255, count: cw * ch * 4)
        t.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
            for y in 0..<ch {
                for x in 0..<cw {
                    var i = Int(b[px + y * w + x])
                    if i >= pal { i = 0 }
                    let p = 0xEC + i * 4, o = (y * cw + x) * 4
                    rgba[o] = b[p + 2]; rgba[o + 1] = b[p + 1]; rgba[o + 2] = b[p]   // BGRA -> RGB
                }
            }
        }
        return image(rgba, cw, ch)
    }

    // ---- drawn from the world mesh ------------------------------------------------------------

    nonisolated private static let px = 32                    // pixels per mesh (sharp in the close-up)
    nonisolated private static let W = 9 * 4 * px, H = 7 * 4 * px  // 1152 x 896
    nonisolated private static let block = 0xB800
    nonisolated private static let version = 2                // bump to redraw cached maps

    nonisolated private static func drawn(game: URL, cache: URL) -> UIImage? {
        let png = cache.appendingPathComponent("worldmap-\(version).png")
        if let d = try? Data(contentsOf: png), let img = UIImage(data: d) { return img }
        guard let map = try? Data(contentsOf: game.appendingPathComponent("data/wm/wm0.map")),
              map.count >= 63 * block else { return nil }
        var pix = [UInt32](repeating: colour(3), count: W * H)
        map.withUnsafeBytes { (all: UnsafeRawBufferPointer) in
            for b in 0..<63 {
                let blk = UnsafeRawBufferPointer(rebasing: all[b * block ..< (b + 1) * block])
                let bx = b % 9, bz = b / 9
                for m in 0..<16 {
                    let off = Int(blk.le32(4 * m))
                    guard off >= 0, off + 4 <= block else { continue }
                    let size = Int(blk.le32(off))
                    let mesh = lzs(blk, start: off + 4, count: min(size, block - off - 4))
                    drawMesh(&pix, mesh, ox: (bx * 4 + m % 4) * px, oz: (bz * 4 + m / 4) * px)
                }
            }
        }
        var rgba = [UInt8](repeating: 255, count: W * H * 4)
        for (i, c) in pix.enumerated() {
            rgba[i * 4] = UInt8(c >> 16 & 0xFF); rgba[i * 4 + 1] = UInt8(c >> 8 & 0xFF); rgba[i * 4 + 2] = UInt8(c & 0xFF)
        }
        guard let img = image(rgba, W, H) else { return nil }
        try? img.pngData()?.write(to: png, options: .atomic)
        return img
    }

    /// Walkmap type to colour (0xRRGGBB).
    nonisolated private static func colour(_ type: Int) -> UInt32 {
        switch type {
        case 0: return 0x588C3C    // grass
        case 1: return 0x2E602C    // forest
        case 2: return 0x786854    // mountain
        case 3, 26: return 0x204078  // sea
        case 4: return 0x466E96    // river crossing
        case 5: return 0x3C6EAA    // river
        case 6: return 0x325AA0    // water
        case 7: return 0x50643C    // swamp
        case 8: return 0xC8B478    // desert
        case 9: return 0x968264    // wasteland
        case 10: return 0xE6EBF0   // snow
        case 11: return 0x6E966E   // riverside
        case 12: return 0x645A50   // cliff
        case 16: return 0x6E7850   // hillside
        case 17: return 0xD2C896   // beach
        case 18: return 0x284678   // sub pen
        case 19: return 0xAA7850   // canyon
        case 20: return 0x827864   // mountain pass
        case 22: return 0x78AADC   // waterfall
        case 24: return 0xD2B46E   // Gold Saucer desert
        case 25: return 0x286E32   // jungle
        case 28: return 0xBEAA78   // desert edge
        default: return 0x8C786E   // bridges, towns' ground, the crater...
        }
    }

    nonisolated private static func drawMesh(_ pix: inout [UInt32], _ m: [UInt8], ox: Int, oz: Int) {
        guard m.count >= 4 else { return }
        func le16(_ o: Int) -> Int { Int(m[o]) | Int(m[o + 1]) << 8 }
        func s16(_ o: Int) -> Float { Float(Int16(bitPattern: UInt16(le16(o)))) }
        let nt = le16(0), nv = le16(2), vo = 4 + nt * 12
        guard vo + nv * 8 <= m.count else { return }
        let s = Float(px) / 8192
        for t in 0..<nt {
            let p = 4 + 12 * t
            let a = Int(m[p]), b = Int(m[p + 1]), c = Int(m[p + 2]), type = Int(m[p + 3]) & 31
            guard a < nv, b < nv, c < nv else { continue }
            fill(&pix, colour(type),
                 Float(ox) + s16(vo + 8 * a) * s, Float(oz) + s16(vo + 8 * a + 4) * s,
                 Float(ox) + s16(vo + 8 * b) * s, Float(oz) + s16(vo + 8 * b + 4) * s,
                 Float(ox) + s16(vo + 8 * c) * s, Float(oz) + s16(vo + 8 * c + 4) * s)
        }
    }

    nonisolated private static func fill(_ pix: inout [UInt32], _ col: UInt32,
                                         _ ax: Float, _ ay: Float, _ bx: Float, _ by: Float, _ cx: Float, _ cy: Float) {
        let den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        guard den != 0 else { return }
        let x0 = max(0, Int(min(ax, bx, cx))), x1 = min(W - 1, Int(max(ax, bx, cx)))
        let y0 = max(0, Int(min(ay, by, cy))), y1 = min(H - 1, Int(max(ay, by, cy)))
        guard x0 <= x1, y0 <= y1 else { return }
        for y in y0...y1 {
            for x in x0...x1 {
                let qx = Float(x) + 0.5, qy = Float(y) + 0.5
                let l1 = ((by - cy) * (qx - cx) + (cx - bx) * (qy - cy)) / den
                let l2 = ((cy - ay) * (qx - cx) + (ax - cx) * (qy - cy)) / den
                if l1 >= -0.01, l2 >= -0.01, 1 - l1 - l2 >= -0.01 { pix[y * W + x] = col }
            }
        }
    }

    /// FF7's LZS (Okumura LZSS, N 4096, F 18, threshold 2), as the core's src/mods/lzs.c.
    nonisolated private static func lzs(_ inp: UnsafeRawBufferPointer, start: Int, count: Int) -> [UInt8] {
        let N = 4096, F = 18
        var ring = [UInt8](repeating: 0, count: N)
        var out: [UInt8] = []
        out.reserveCapacity(4096)
        var r = N - F, flags = 0, ip = start
        let end = start + max(0, count)
        while true {
            flags >>= 1
            if flags & 256 == 0 {
                if ip >= end { break }
                flags = Int(inp[ip]) | 0xFF00; ip += 1
            }
            if flags & 1 != 0 {
                if ip >= end { break }
                let c = inp[ip]; ip += 1
                out.append(c); ring[r] = c; r = (r + 1) & (N - 1)
            } else {
                if ip + 1 >= end { break }
                let i = Int(inp[ip]) | (Int(inp[ip + 1]) & 0xF0) << 4, j = (Int(inp[ip + 1]) & 0x0F) + 2
                ip += 2
                for k in 0...j {
                    let c = ring[(i + k) & (N - 1)]
                    out.append(c); ring[r] = c; r = (r + 1) & (N - 1)
                }
            }
        }
        return out
    }

    nonisolated private static func image(_ rgba: [UInt8], _ w: Int, _ h: Int) -> UIImage? {
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                               space: CGColorSpaceCreateDeviceRGB(),
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return UIImage(cgImage: cg)
    }
}

private extension Data {
    func le32(_ o: Int) -> UInt32 {
        let s = startIndex + o
        return UInt32(self[s]) | UInt32(self[s + 1]) << 8 | UInt32(self[s + 2]) << 16 | UInt32(self[s + 3]) << 24
    }
}

private extension UnsafeRawBufferPointer {
    func le32(_ o: Int) -> UInt32 {
        UInt32(self[o]) | UInt32(self[o + 1]) << 8 | UInt32(self[o + 2]) << 16 | UInt32(self[o + 3]) << 24
    }
}

/// The world map with where the party and its vehicles are (from the savemap when the party is
/// not on the world map now), as Android's bottom screen draws it. A close-up about 7 meshes wide
/// follows the party, with a cone the way it last moved; a tap switches to the whole world and
/// back, remembered (Android 2.0.44).
struct PanelWorldMap: View {
    let state: CompanionSnapshot
    @ObservedObject private var map = WorldMap.shared
    @AppStorage("ff7.worldClose") private var closeUp = true
    /// The close-up's centre (world units), easing after the party.
    @State private var centre: CGPoint?
    /// The way the party faces: the way it last moved (radians, x east, z south).
    @State private var lastAt: CGPoint?
    @State private var heading: CGFloat?

    // the map trimmed of its open-sea border (the land spans 5..95.5% across, 3..97.5% down)
    private static let cx0: CGFloat = 0.05, cx1: CGFloat = 0.955, cz0: CGFloat = 0.03, cz1: CGFloat = 0.975
    private static let mesh: CGFloat = 8192

    var body: some View {
        Group {
            if let img = map.image {
                GeometryReader { geo in
                    let close = closeUp && state.you != nil
                    let view = viewRect(geo.size, close: close)
                    let fit = close ? CGRect(origin: .zero, size: geo.size) : fitRect(in: geo.size)
                    let kx = fit.width / view.width, kz = fit.height / view.height
                    let pic = close ? (map.sharp ?? img) : img
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: pic)
                            .resizable()
                            .interpolation(close ? .high : .medium)
                            .frame(width: CGFloat(WorldMap.worldW) * kx, height: CGFloat(WorldMap.worldH) * kz)
                            .offset(x: -view.minX * kx, y: -view.minY * kz)
                            .frame(width: fit.width, height: fit.height, alignment: .topLeading)
                            .clipped()
                            .overlay(Rectangle().stroke(Color.white.opacity(0.5), lineWidth: 1))
                        if close, let you = state.you, let h = heading {
                            Cone(heading: h)
                                .fill(RadialGradient(colors: [Color(red: 0.96, green: 0.78, blue: 0.29).opacity(0.44), .clear],
                                                     center: .center, startRadius: 0, endRadius: 40))
                                .frame(width: 80, height: 80)
                                .position(point(you.x, you.z, view, kx, kz))
                        }
                        ForEach(Array(state.veh.enumerated()), id: \.offset) { _, v in
                            let p = point(v.x, v.z, view, kx, kz)
                            if CGRect(origin: .zero, size: fit.size).contains(p) {
                                Text(Self.emoji(v.kind))
                                    .font(.system(size: 13))
                                    .frame(width: 24, height: 24)
                                    .background(Circle().fill(Color(red: 0.06, green: 0.09, blue: 0.19).opacity(0.7)))
                                    .position(p)
                            }
                        }
                        if let you = state.you {
                            YouMarker(live: state.wx != nil)
                                .position(point(you.x, you.z, view, kx, kz))
                        }
                        legend.padding(6).frame(width: fit.width, height: fit.height, alignment: .bottomLeading)
                        if state.you != nil {
                            Text(close ? "Tap: whole world" : "Tap: close-up")
                                .font(.system(size: 11, weight: .semibold))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(Color(red: 0.06, green: 0.09, blue: 0.19).opacity(0.7)))
                                .padding(6)
                                .frame(width: fit.width, height: fit.height, alignment: .topTrailing)
                        }
                    }
                    .frame(width: fit.width, height: fit.height)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard state.you != nil else { return }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        closeUp.toggle()
                        centre = nil
                    }
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)
                }
            } else {
                PanelNote(text: map.missing ? "The world map shows here once the game files are in place."
                                            : "Drawing the world map…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { map.load(); follow() }
        .onChange(of: state.wx) { follow() }
        .onChange(of: state.wz) { follow() }
    }

    /// The world units in view: the close-up around the eased centre, or the trimmed world.
    private func viewRect(_ size: CGSize, close: Bool) -> CGRect {
        let W = CGFloat(WorldMap.worldW), H = CGFloat(WorldMap.worldH)
        guard close, let you = state.you else {
            return CGRect(x: Self.cx0 * W, y: Self.cz0 * H, width: (Self.cx1 - Self.cx0) * W, height: (Self.cz1 - Self.cz0) * H)
        }
        let vw = 7 * Self.mesh, vh = min(vw * size.height / max(1, size.width), H)
        let c = centre ?? target(CGPoint(x: you.x, y: you.z), vw, vh)
        return CGRect(x: c.x - vw / 2, y: c.y - vh / 2, width: vw, height: vh)
    }

    /// The close-up's centre for the party: never past the world's edge.
    private func target(_ p: CGPoint, _ vw: CGFloat, _ vh: CGFloat) -> CGPoint {
        let W = CGFloat(WorldMap.worldW), H = CGFloat(WorldMap.worldH)
        return CGPoint(x: max(vw / 2, min(W - vw / 2, p.x)), y: max(vh / 2, min(H - vh / 2, p.y)))
    }

    /// Each move on the world map: the centre eases after the party (a jump snaps), and the
    /// facing follows the way it moved.
    private func follow() {
        guard let you = state.you else { return }
        let p = CGPoint(x: you.x, y: you.z)
        if state.wx != nil {
            if let l = lastAt, hypot(p.x - l.x, p.y - l.y) > 300 {
                heading = atan2(p.y - l.y, p.x - l.x)
                lastAt = p
            } else if lastAt.map({ hypot(p.x - $0.x, p.y - $0.y) > 8 * Self.mesh }) ?? true {
                lastAt = p
            }
        }
        let vw = 7 * Self.mesh, vh = min(vw * 0.6, CGFloat(WorldMap.worldH))
        let t = target(p, vw, vh)
        if let c = centre, hypot(t.x - c.x, t.y - c.y) <= 4 * Self.mesh {
            withAnimation(.easeOut(duration: 0.3)) { centre = t }
        } else {
            centre = t
        }
    }

    private func fitRect(in size: CGSize) -> CGRect {
        let cw = (Self.cx1 - Self.cx0) * CGFloat(WorldMap.worldW), ch = (Self.cz1 - Self.cz0) * CGFloat(WorldMap.worldH)
        var w = size.width, h = w * ch / cw
        if h > size.height { h = size.height; w = h * cw / ch }
        return CGRect(x: 0, y: 0, width: max(w, 1), height: max(h, 1))
    }

    private func point(_ x: Int, _ z: Int, _ view: CGRect, _ kx: CGFloat, _ kz: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(x) - view.minX) * kx, y: (CGFloat(z) - view.minY) * kz)
    }

    private var legend: some View {
        let kinds = state.veh.map(\.kind).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return HStack(spacing: 8) {
            if state.you != nil {
                HStack(spacing: 4) {
                    Circle().fill(Color(red: 0.88, green: 0.16, blue: 0.16)).frame(width: 9, height: 9)
                    Text(state.wx != nil ? "You" : "You (last visit)")
                }
            }
            ForEach(kinds, id: \.self) { k in
                HStack(spacing: 3) { Text(Self.emoji(k)); Text(Self.name(k)) }
            }
        }
        .font(.system(size: 11, weight: .semibold))
        .padding(.horizontal, 7).padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 7).fill(Color(red: 0.06, green: 0.09, blue: 0.19).opacity(0.7)))
        .opacity(state.you == nil && kinds.isEmpty ? 0 : 1)
    }

    private static func emoji(_ kind: String) -> String {
        switch kind {
        case "highwind": return "✈️"
        case "buggy": return "🚙"
        case "bronco": return "🛩️"
        case "chocobo": return "🐤"
        case "submarine": return "🚢"
        case "ultima": return "🐉"
        default: return "•"
        }
    }

    private static func name(_ kind: String) -> String {
        switch kind {
        case "highwind": return "Highwind"
        case "buggy": return "Buggy"
        case "bronco": return "Tiny Bronco"
        case "chocobo": return "Chocobo"
        case "submarine": return "Submarine"
        case "ultima": return "Ultimate Weapon"
        default: return kind.capitalized
        }
    }
}

/// The way the party faces on the close-up: a 64° wedge from the centre.
private struct Cone: Shape {
    let heading: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY), R = r.width / 2
        p.move(to: c)
        for j in -8...8 {
            let a = heading + CGFloat(j) * 4 * .pi / 180
            p.addLine(to: CGPoint(x: c.x + cos(a) * R, y: c.y + sin(a) * R))
        }
        p.closeSubpath()
        return p
    }
}

/// The party's place: a red dot, pulsing while the party is on the world map now.
private struct YouMarker: View {
    let live: Bool
    @State private var pulse = false

    var body: some View {
        ZStack {
            if live {
                Circle().fill(Color.red.opacity(0.38))
                    .frame(width: 26, height: 26)
                    .scaleEffect(pulse ? 1 : 0.55)
            }
            Circle().fill(.white).frame(width: 10, height: 10)
            Circle().fill(Color(red: 0.88, green: 0.16, blue: 0.16)).frame(width: 7, height: 7)
        }
        .onAppear {
            guard live else { return }
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}
