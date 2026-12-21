import SwiftUI
import UIKit

/// Where the game's picture (4:3, or 16:9 widescreen: AspectMode) and the on-screen pad go on a
/// screen of a given size. The
/// picture is always as large as the screen allows. On a wide screen (an iPhone in landscape)
/// the pad fits in the black bars beside it; where the bars are narrow (iPhone Duo, iPad) the pad
/// lies over the picture's edges at full size, as touch games do.
///
/// The d-pad and face buttons sit in the bottom corners, measured from the screen edge (the
/// bottom corners are clear on every iPhone and iPad). The top rows (quit, L1/Select,
/// Start/R1) sit below the top safe area, and lower still when the screen has side insets: the
/// iPhone Duo's outer camera is in a top corner, an iPhone's Dynamic Island mid-height.
///
/// Recomputed whenever the screen changes size: rotation, iPhone Duo folding, split screen.
///
/// Portrait (the iPhone Duo open or half-folded, an iPad): the picture spans the width at the
/// top, kept in the top half so it stays above the Duo's fold. The bottom half is the
/// companion screen, narrowed to a centre column: the status panel (CompanionPanel) with
/// its touch buttons below it. The pad keeps to the side columns (L1/Select over the d-pad on
/// the left; quit, Start/R1 over the face buttons on the right), so a thumb on the pad never
/// lands on Save or Load. The d-pad and face buttons sit high in the columns, where a thumb
/// reaches with the hands holding the lower edge.
///
/// Side by side (Settings › Status panel, landscape only): the picture on one side at its aspect
/// ratio and the status panel with its buttons on the other, full height (Swap sides: the panel
/// on the left). With the panel on the right the face buttons stand in a column at the screen's
/// edge beyond it; with it on the left the d-pad lies over its lower corner (PadLayout). As FF7Recomp for
/// Android's Side by side layout (1.1.35-1.1.37).
///
/// TV mode (TVScreen: the game on a TV): no picture here. Sideways, the status panel takes all
/// the room the pad leaves, the whole height: the face buttons in a narrow column at the right
/// edge as side by side with the panel on the right, and as much room at the left, with L1 /
/// R1 and Select / Start in two rows at its top (clear of a camera mid-height on that edge) and
/// the d-pad level with OK. Each side keeps room past its buttons to move them. Upright, the panel takes the
/// whole height between the pad's columns, which stay slim (at most 0.85 of a cluster) so the
/// panel has the width. Settings › Size and layout edits the TV layout too (its own key, -tv).
///
/// Where each part goes exactly, and the player's own layout: PadLayout.swift.
struct PlayLayout {
    /// Side by side: which side of the screen the status panel takes.
    enum PanelSide: String { case left, right }

    static let button: CGFloat = 48          // d-pad / face button side at scale 1
    static let gap: CGFloat = 4
    static let cluster = button * 3 + gap * 2 // 152: one d-pad or face-button cluster
    static let edge: CGFloat = 8              // margin to the screen edge and the picture
    static let faceColumn: CGFloat = 92       // side by side, panel on the right: the face buttons' column
    static let tvSide: CGFloat = 152          // TV mode, sideways: each side's room for the pad (two pills wide)

    let screen: CGSize
    let picture: CGRect
    let scale: CGFloat
    let column: CGFloat        // width of one pad column (a cluster at this scale)
    let leftX: CGFloat         // centre x of the d-pad
    let rightX: CGFloat        // centre x of the face buttons
    let rowLeftX: CGFloat      // centre x of L1 / Select
    let rowRightX: CGFloat     // centre x of Start / R1
    let quitX: CGFloat         // centre x of the quit button
    let topY: CGFloat          // top of the L1/Select and Start/R1 rows
    let quitY: CGFloat         // top of the quit button
    let bottomY: CGFloat       // bottom of the pad area
    let clusterY: CGFloat      // centre y of the d-pad and the face buttons
    let showsPad: Bool         // the on-screen pad is drawn (hidden with a controller: TouchPadMode)
    let panel: CGRect?         // portrait: the status panel
    let deck: CGRect?          // portrait: the panel's command buttons
    let deckColumns: Int       // buttons per row in the deck
    let panelSide: PanelSide?  // landscape side by side: the panel's side (nil: not side by side)
    /// TV mode: the game is on a TV, the status panel and the pad here.
    private(set) var tv = false
    /// The player's pad layout is kept per screen size, and apart for each Side by side panel side
    /// and for TV mode.
    var padKey: String {
        PadSettings.screenKey(screen) + (tv ? "-tv" : panelSide.map { "-beside-\($0.rawValue)" } ?? "")
    }
    /// The quit and guide buttons sit on the status panel's top right, which keeps that room free
    /// (with the pad shown side by side they stand in the face-button column instead).
    var panelReservesQuit: Bool { !showsPad && panelSide != .left }
    /// Side by side with the panel on the right and the pad shown: quit in the top-right corner
    /// above the face buttons, the guide button under it rather than beside it.
    var guideBelowQuit: Bool { panelSide == .right && showsPad }

    /// `aspect`: the picture's width over its height (4:3 or 16:9). `pictureAtTop`: in landscape,
    /// the picture keeps to the top of the screen, for the screen reflection below it. `fold`:
    /// upright, the screen folds across the middle (the iPhone Duo), so nothing sits there.
    /// `sideBySide`: in landscape, the status panel beside the picture, on that side.
    /// `tv`: TV mode, no picture on this screen.
    init(size: CGSize, safe: EdgeInsets, padHidden: Bool = false, aspect: CGFloat = 4.0 / 3.0,
         pictureAtTop: Bool = false, fold: Bool = true, sideBySide: PanelSide? = nil, tv: Bool = false) {
        if tv && size.height > size.width {
            self.init(portrait: size, safe: safe, padHidden: padHidden, aspect: aspect, fold: fold, picture: false)
            self.tv = true
        } else if tv {
            self.init(tv: size, safe: safe, padHidden: padHidden)
        } else if size.height > size.width {
            self.init(portrait: size, safe: safe, padHidden: padHidden, aspect: aspect, fold: fold)
        } else if let side = sideBySide {
            self.init(sideBySide: size, safe: safe, padHidden: padHidden, aspect: aspect, side: side)
        } else {
            self.init(landscape: size, safe: safe, padHidden: padHidden, aspect: aspect, atTop: pictureAtTop)
        }
    }

    /// Landscape on a screen near 4:3 (an iPad) with a picture that leaves a band below it worth
    /// mirroring into (16:9 does; 4:3 fills the height).
    static func reflectsInLandscape(size: CGSize, aspect: CGFloat) -> Bool {
        guard size.width > size.height, PlayOrientation.allowsPortrait(size, hingeOpen: nil) else { return false }
        let height = min(size.width, size.height * aspect) / aspect
        return size.height - height >= size.height * 0.12
    }

    private init(landscape size: CGSize, safe: EdgeInsets, padHidden: Bool, aspect: CGFloat, atTop: Bool) {
        screen = size
        let width = min(size.width, size.height * aspect)
        let height = width / aspect
        picture = CGRect(x: (size.width - width) / 2, y: atTop ? safe.top : (size.height - height) / 2,
                         width: width, height: height)
        // In the bars when a cluster fits there at 85 % or more; otherwise over the picture,
        // full size on a tall screen and 85 % on a short one (an iPhone Duo's outer screen).
        let bar = picture.minX
        let fit = (bar - 2 * Self.edge) / Self.cluster
        let scale: CGFloat = fit >= 0.85 ? min(1, fit) : (size.height >= 600 ? 1 : 0.85)
        self.scale = scale
        column = Self.cluster * scale
        let inset = max(Self.edge, (bar - column) / 2)      // centre the column in a wide bar
        rowLeftX = inset + column / 2
        rowRightX = size.width - inset - column / 2
        if fit >= 0.85 {
            leftX = rowLeftX
            rightX = rowRightX
        } else {
            // Over the picture: the clusters keep inside the side safe area, which on an iPhone
            // Duo's outer screen keeps them off the camera (in the bottom corner when the screen
            // is turned that way). The top rows are low enough to clear a top-corner camera.
            leftX = safe.leading + Self.edge + column / 2
            rightX = size.width - safe.trailing - Self.edge - column / 2
        }
        let sideInsets = safe.leading > 0 || safe.trailing > 0
        quitX = rowRightX + column / 2 - 18 * scale
        quitY = safe.top + 2 * Self.edge
        topY = sideInsets ? safe.top + 72 : quitY + 36 * scale + Self.edge   // below quit
        bottomY = size.height - Self.edge
        clusterY = bottomY - column / 2
        showsPad = !padHidden
        panel = nil
        deck = nil
        deckColumns = 0
        panelSide = nil
    }

    /// Landscape, side by side: the panel column (at least 320 wide) on one side, the picture as
    /// large as the rest allows (at least 55 % of the width, at most the full height), centred
    /// top to bottom. The pad over the
    /// picture's edges as on a screen with narrow bars; quit in the screen's top-right corner.
    private init(sideBySide size: CGSize, safe: EdgeInsets, padHidden: Bool, aspect: CGFloat, side: PanelSide) {
        screen = size
        panelSide = side
        let gutter: CGFloat = 8
        let scale: CGFloat = size.height >= 600 ? 1 : 0.85
        // panel on the right: the face buttons stand in a column at the screen's right edge,
        // beyond the panel; it gets the side inset, widened to fit them (PadLayout)
        let faceRoom = side == .right && !padHidden ? Self.faceColumn * scale : 0
        let x0 = safe.leading + Self.edge
        let x1 = size.width - max(safe.trailing + Self.edge, faceRoom)
        let usable = x1 - x0
        let top = safe.top + Self.edge, bottom = size.height - max(safe.bottom, Self.edge)
        let tallest = (bottom - top) * aspect                   // the picture at the full height
        let width = min(tallest, max(usable - 320 - gutter, usable * 0.55))
        let panelWidth = usable - width - gutter
        let height = width / aspect
        picture = CGRect(x: side == .right ? x0 : x1 - width, y: (size.height - height) / 2,
                         width: width, height: height)
        let px = side == .right ? x1 - panelWidth : x0
        let deckHeight: CGFloat = CompanionDeck.rowHeight
        deckColumns = 5
        deck = CGRect(x: px, y: bottom - deckHeight, width: panelWidth, height: deckHeight)
        panel = CGRect(x: px, y: top, width: panelWidth, height: bottom - deckHeight - Self.edge - top)

        self.scale = scale
        column = Self.cluster * scale
        // over the picture, inside the screen's side safe area
        let gl = side == .right ? safe.leading + Self.edge : picture.minX + Self.edge
        let gr = side == .right ? picture.maxX - Self.edge : size.width - safe.trailing - Self.edge
        leftX = gl + column / 2
        rightX = gr - column / 2
        rowLeftX = leftX
        rowRightX = rightX
        if side == .right && !padHidden {
            // quit and the guide button stacked in the face-button column's top-right corner
            quitX = size.width - 33 * scale
            quitY = safe.top + 2 * Self.edge
            topY = quitY
        } else if side == .right {
            // no pad: quit and the guide button end the panel's top row, on its 34 pt window
            quitX = x1 - 18 * scale
            quitY = top + 17 - 18 * scale
            topY = safe.top + 2 * Self.edge
        } else {
            quitX = size.width - safe.trailing - Self.edge - 18 * scale
            quitY = safe.top + 2 * Self.edge
            topY = quitY + 36 * scale + Self.edge
        }
        bottomY = size.height - Self.edge
        clusterY = bottomY - column / 2
        showsPad = !padHidden
    }

    /// TV mode, sideways: the status panel as wide and tall as the pad allows; the face buttons'
    /// column at the right edge as side by side with the panel on the right (quit and the guide
    /// button at its top); at the left L1 / R1 and Select / Start in two rows and the d-pad level
    /// with OK. With the pad hidden the panel takes the width.
    private init(tv size: CGSize, safe: EdgeInsets, padHidden: Bool) {
        screen = size
        panelSide = .right
        tv = true
        let gutter: CGFloat = 8
        let scale: CGFloat = size.height >= 600 ? 1 : 0.85
        self.scale = scale
        column = Self.cluster * 0.73 * scale + 4       // the d-pad's column: a side by side d-pad
        // each side keeps some room past its buttons, to move them in Size and layout
        let room = padHidden ? 0 : Self.tvSide * scale
        let x0 = padHidden ? safe.leading + Self.edge : Self.edge
        let x1 = size.width - max(safe.trailing + Self.edge, room + (padHidden ? 0 : gutter))
        let top = safe.top + Self.edge, bottom = size.height - max(safe.bottom, Self.edge)
        // the d-pad sits mid-height, so it keeps clear of a camera on that edge, and the panel of it
        let padX = max(x0, safe.leading) + column / 2
        let px = padHidden ? x0 : max(x0 + room, padX + column / 2) + gutter
        picture = CGRect(x: x0, y: top, width: 0, height: 0)
        let deckHeight: CGFloat = CompanionDeck.rowHeight
        deckColumns = 5
        // never negative (the first pass, with no size yet): a CGRect would report it as positive
        let pw = max(0, x1 - px)
        deck = CGRect(x: px, y: bottom - deckHeight, width: pw, height: deckHeight)
        panel = CGRect(x: px, y: top, width: pw, height: max(0, bottom - deckHeight - Self.edge - top))
        leftX = padX
        rightX = x1 + room / 2
        rowLeftX = x0 + room / 2    // L1 / R1, and Select / Start under them (PadLayout)
        rowRightX = rowLeftX
        if padHidden {
            // quit and the guide button end the panel's top row
            quitX = x1 - 18 * scale
            quitY = top + 17 - 18 * scale
        } else {
            quitX = size.width - 33 * scale
            quitY = safe.top + 2 * Self.edge
        }
        topY = safe.top + 2 * Self.edge
        bottomY = size.height - Self.edge
        clusterY = bottomY - column / 2
        showsPad = !padHidden
    }

    /// Upright: picture on top; pad columns at the sides and the status panel between them.
    /// With a fold (the iPhone Duo folds across the middle) the picture keeps to the top half and
    /// everything else starts below the middle, so nothing sits on the fold. Without one (an
    /// iPad) the picture is at the top of the screen and the rest uses all the space below it.
    /// `picture` false (TV mode): no picture, the rest starts at the top.
    private init(portrait size: CGSize, safe: EdgeInsets, padHidden: Bool, aspect: CGFloat, fold: Bool, picture show: Bool = true) {
        screen = size
        let half = size.height / 2
        let width = min(size.width, ((fold ? half : size.height * 0.6) - safe.top) * aspect)
        let height = width / aspect
        picture = show ? CGRect(x: (size.width - width) / 2, y: fold ? max(safe.top, half - height) : safe.top,
                                width: width, height: height)
                       : CGRect(x: 0, y: safe.top, width: size.width, height: 0)
        let gap: CGFloat = 16                                   // clearance below the middle / the picture
        let top = show ? (fold ? max(picture.maxY, half) : picture.maxY) + gap : safe.top + gap
        let left = safe.leading + 2 * Self.edge
        let right = size.width - safe.trailing - 2 * Self.edge
        bottomY = size.height - max(safe.bottom, Self.edge) - Self.edge
        showsPad = !padHidden

        // pad columns as large as leaves the centre at least 380 wide (up to 1.2x), and as fit
        // the height: quit (36), a shoulder row (40) and a cluster (152), with gaps. (320 and a
        // 20 gutter before 0.6.3: the status panel's tabs want the room.)
        let gutter: CGFloat = 10                                // between the pad and the panel
        let fitWidth = (right - left - 2 * gutter - 380) / (2 * Self.cluster)
        let fitHeight = (bottomY - top - 2 * Self.edge - 20) / (36 + 40 + Self.cluster)
        // TV mode: no picture above, so the columns would grow to their largest and squeeze the
        // panel; slimmer, as sideways in TV mode (0.85)
        let scale = max(0.6, min(show ? 1.2 : 0.85, fitWidth, fitHeight))
        self.scale = scale
        column = Self.cluster * scale
        leftX = left + column / 2
        rightX = right - column / 2
        rowLeftX = leftX
        rowRightX = rightX
        quitX = right - 18 * scale
        quitY = top
        topY = top + 36 * scale + Self.edge
        // the d-pad and face buttons high in the columns, not at the bottom: holding the Duo
        // upright, the hands rest on its lower edge and the thumbs reach up
        let rowBottom = topY + 40 * scale
        clusterY = min(bottomY - column / 2,
                       rowBottom + max(column / 2 + 2 * Self.edge, (bottomY - rowBottom) * 0.36))

        // the centre column: status panel above, its buttons (3 x 2) below
        // with the on-screen pad hidden (a controller), the panel takes the whole width
        let x0 = padHidden ? left : left + column + gutter, x1 = padHidden ? right : right - column - gutter
        let deckHeight: CGFloat = CompanionDeck.rowHeight
        deckColumns = 5
        let pw = max(0, x1 - x0)
        deck = CGRect(x: x0, y: bottomY - deckHeight, width: pw, height: deckHeight)
        panel = CGRect(x: x0, y: top, width: pw, height: max(0, bottomY - deckHeight - Self.edge - top))
        panelSide = nil
    }
}

/// On-screen pad: the parts PlayLayout.padItems places (Settings > Buttons shown, Size and
/// layout), and quit in the top-right corner. Feeds PadInput, which merges it with any game
/// controller.
struct TouchPadView: View {
    let layout: PlayLayout
    /// The guide is open (the book drawn filled).
    var guideOpen = false
    /// The book beside quit: the player's guides (GuideView).
    var onGuide: () -> Void = {}
    /// The pad's buttons and d-pad step aside (the battle tray is up, or the side tray open); quit and the guide stay.
    var padHidden = false
    let onQuit: () -> Void

    @State private var held: UInt16 = 0
    @AppStorage(PadSettings.shownKey) private var hiddenList = ""
    @AppStorage(PadSettings.layoutKey) private var layoutJSON = ""
    @AppStorage(DpadStyle.key) private var dpadStyle = DpadStyle.ring

    var body: some View {
        let items = layout.padItems(
            shown: PadSettings.shown(hiddenList),
            adjust: PadSettings.layouts(layoutJSON)[layout.padKey] ?? [:])
        let quitSide = 36 * layout.scale
        ZStack(alignment: .topLeading) {
            if !items.isEmpty && !padHidden {
                ZStack(alignment: .topLeading) {
                    ForEach(items) { PadItemView(item: $0, held: held, dpadStyle: dpadStyle) }
                }
                .allowsHitTesting(false)          // PadTouchSurface takes the touches
                PadTouchSurface(items: items, scale: layout.scale) { bits in
                    held = bits
                    PadInput.shared.setTouchButtons(bits)
                }
            }
            Button(action: onQuit) {
                Image(systemName: "xmark")
                    .font(.callout.weight(.semibold))
                    .frame(width: quitSide, height: quitSide)
                    .background(Color.white.opacity(0.14), in: Circle())
                    .foregroundStyle(.white.opacity(0.9))
            }
            .accessibilityLabel("Quit")
            .position(x: layout.quitX, y: layout.quitY + quitSide / 2)

            Button(action: onGuide) {
                Image(systemName: guideOpen ? "book.fill" : "book")
                    .font(.callout.weight(.semibold))
                    .frame(width: quitSide, height: quitSide)
                    .background(Color.white.opacity(guideOpen ? 0.3 : 0.14), in: Circle())
                    .foregroundStyle(.white.opacity(0.9))
            }
            .accessibilityLabel(guideOpen ? "Close the guide" : "Guide")
            .position(x: layout.guideBelowQuit ? layout.quitX : layout.quitX - quitSide - 10 * layout.scale,
                      y: layout.quitY + quitSide / 2 + (layout.guideBelowQuit ? quitSide + 10 * layout.scale : 0))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.2), value: padHidden)
        .onChange(of: padHidden) { _, hidden in
            // nothing stays held while the pad is away
            if hidden { held = 0; PadInput.shared.setTouchButtons(0) }
        }
        .onDisappear {
            held = 0
            PadInput.shared.setTouchButtons(0)
        }
    }
}

/// The pad's touches, every finger at once, in UIKit (lower latency than SwiftUI gestures, and
/// a finger can slide from button to button):
/// - the d-pad: the direction is where the thumb is from its centre, 8 ways (diagonals press
///   two), and sliding changes direction without lifting;
/// - the face buttons (OK, Back, Menu, Switch): the one nearest the finger, sliding from one
///   to another;
/// - L1, Select, Start, R1: the button under the finger.
/// A finger keeps to the part it touched first, so a thumb drifting off the d-pad still steers.
/// Touches anywhere else pass through (the status panel, its buttons, the quit button).
struct PadTouchSurface: UIViewRepresentable {
    let items: [PadItem]
    let scale: CGFloat
    let onChange: (UInt16) -> Void

    func makeUIView(context: Context) -> PadTouchView {
        let v = PadTouchView()
        v.isMultipleTouchEnabled = true
        v.backgroundColor = .clear
        updateUIView(v, context: context)
        return v
    }

    func updateUIView(_ v: PadTouchView, context: Context) {
        v.items = items
        v.scale = scale
        v.onChange = onChange
    }

    static func dismantleUIView(_ v: PadTouchView, coordinator: ()) {
        v.releaseAll()
    }
}

final class PadTouchView: UIView {
    var items: [PadItem] = []
    var scale: CGFloat = 1
    var onChange: ((UInt16) -> Void)?

    private enum Area { case dpad, face, row(UInt16) }
    private var touchArea: [ObjectIdentifier: Area] = [:]
    private var touchBits: [ObjectIdentifier: UInt16] = [:]
    private var sent: UInt16 = 0

    private static let up = UInt16(FF7_PAD_DPAD_UP), down = UInt16(FF7_PAD_DPAD_DOWN)
    private static let left = UInt16(FF7_PAD_DPAD_LEFT), right = UInt16(FF7_PAD_DPAD_RIGHT)

    private var dpad: PadItem? { items.first { $0.element == .dpad } }
    private var faces: [PadItem] { items.filter { $0.element.isFace } }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    private func area(at p: CGPoint) -> Area? {
        if let d = dpad, distance(p, d.center) <= d.radius + 14 * scale { return .dpad }
        if faces.contains(where: { distance(p, $0.center) <= $0.radius + 8 * scale }) { return .face }
        let slop = 6 * scale
        if let row = items.first(where: { !$0.element.isRound && $0.frame.insetBy(dx: -slop, dy: -slop).contains(p) }) {
            return .row(row.element.bit)
        }
        return nil
    }

    private func bits(_ area: Area, at p: CGPoint) -> UInt16 {
        switch area {
        case .dpad:
            guard let d = dpad else { return 0 }
            let dx = p.x - d.center.x, dy = p.y - d.center.y
            guard hypot(dx, dy) > d.radius * 0.2 else { return 0 }      // the centre: no direction
            // 8 sectors of 45°: right, down-right, down, ... (screen y grows down)
            let sector = Int((atan2(dy, dx) / (.pi / 4)).rounded()) & 7
            let dirs: [UInt16] = [Self.right, Self.right | Self.down, Self.down, Self.down | Self.left,
                                  Self.left, Self.left | Self.up, Self.up, Self.up | Self.right]
            return dirs[sector]
        case .face:
            // the button whose edge is nearest; nothing once the finger has slid well away
            guard let nearest = faces.min(by: {
                distance(p, $0.center) - $0.radius < distance(p, $1.center) - $1.radius
            }) else { return 0 }
            return distance(p, nearest.center) - nearest.radius < 28 * scale ? nearest.element.bit : 0
        case .row(let bit):
            let slop = 6 * scale
            let inside = items.contains { $0.element.bit == bit && $0.frame.insetBy(dx: -slop, dy: -slop).contains(p) }
            return inside ? bit : 0
        }
    }

    // MARK: touches

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        area(at: point) != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            guard let a = area(at: p) else { continue }
            touchArea[ObjectIdentifier(t)] = a
            touchBits[ObjectIdentifier(t)] = bits(a, at: p)
        }
        publish()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let a = touchArea[ObjectIdentifier(t)] else { continue }
            touchBits[ObjectIdentifier(t)] = bits(a, at: t.location(in: self))
        }
        publish()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }

    private func end(_ touches: Set<UITouch>) {
        for t in touches {
            touchArea[ObjectIdentifier(t)] = nil
            touchBits[ObjectIdentifier(t)] = nil
        }
        publish()
    }

    func releaseAll() {
        touchArea.removeAll()
        touchBits.removeAll()
        publish()
    }

    private func publish() {
        let held = touchBits.values.reduce(UInt16(0)) { $0 | $1 }
        guard held != sent else { return }
        sent = held
        onChange?(held)
    }
}

/// When the on-screen pad shows (Settings > Controls).
enum TouchPadMode: String, CaseIterable, Identifiable {
    case auto, always, never
    static let key = "ff7.touchPad"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return "Hide with a controller"
        case .always: return "Always show"
        case .never: return "Never show"
        }
    }
    /// Whether the pad hides, given whether a game controller is connected.
    func hidesPad(controller: Bool) -> Bool {
        switch self {
        case .auto: return controller
        case .always: return false
        case .never: return true
        }
    }
}
