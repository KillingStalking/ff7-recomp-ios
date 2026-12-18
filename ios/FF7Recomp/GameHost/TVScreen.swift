import SwiftUI
import UIKit

/// TV mode: with a TV connected (AirPlay Screen Mirroring, or a cable), the game plays on the TV
/// and the device shows the status panel full screen, with the on-screen pad beside it.
///
/// iOS gives the app a second scene for the TV (the external-display role: from iOS 27 offered by
/// the play view, TVAccessory; before that AppDelegate). Its
/// window shows the game's picture while a game is open, and FF7Recomp's name before then. The
/// engine draws into one CAMetalLayer for its whole life (bgfx takes it at boot), so the game's
/// view itself moves between the device and the TV (GameSurface); the engine only sees the
/// drawable's size change, as when an iPhone Duo folds.
@MainActor
final class TVScreen: ObservableObject {
    static let shared = TVScreen()

    /// A TV is connected and FF7Recomp has a window on it.
    @Published private(set) var connected = TVScreen.pretend
    /// -FF7TVMode (debug builds): the device's side of TV mode with no TV (the simulator's TV
    /// only mirrors the screen), for looking at the layout.
    #if DEBUG
    static let pretend = ProcessInfo.processInfo.arguments.contains("-FF7TVMode")
    #else
    static let pretend = false
    #endif
    /// The play view is open (GameHostView): the game's picture goes to the TV.
    @Published var gameOpen = false
    /// Picking up where the player left off (ResumeCover): the TV is covered while the device is.
    @Published var resumeCover: (info: ResumeState.Info, art: UIImage?)?
    /// The play view's achievement and Enemy Skill banners, shown here with the picture.
    @Published var unlocked: (name: String, points: Int)?
    @Published var eskillNote: String?

    /// Whether the game's picture is on the TV now.
    var playsOnTV: Bool { connected && gameOpen }

    fileprivate func set(connected: Bool) {
        guard connected != self.connected else { return }
        self.connected = connected
        EventLog.write("TV \(connected ? "connected" : "gone")")
    }
}

/// The TV's scene: a window with TVRootView. Named in Info.plist's scene manifest.
@objc(FF7TVSceneDelegate)
final class TVSceneDelegate: NSObject, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: TVRootView())
        host.view.backgroundColor = .black
        window.rootViewController = host
        window.isHidden = false
        self.window = window
        let size = scene.screen.bounds.size
        EventLog.write("TV screen \(Int(size.width))x\(Int(size.height)) @\(scene.screen.scale)x, \(scene.screen.maximumFramesPerSecond) Hz")
        Task { @MainActor in TVScreen.shared.set(connected: true) }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        Task { @MainActor in TVScreen.shared.set(connected: false) }
        window = nil
    }
}

/// What the TV shows: the game's picture, as large as the TV allows at the picture's own aspect
/// ratio; before a game is open, FF7Recomp's name.
struct TVRootView: View {
    @ObservedObject private var tv = TVScreen.shared

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if tv.playsOnTV {
                    let aspect = AspectMode.playing.ratio
                    let width = min(geo.size.width, geo.size.height * aspect)
                    MetalSurfaceView(onTV: true)
                        .frame(width: width, height: width / aspect)
                    // over the game's view, not instead of it: the engine draws on underneath
                    if let cover = tv.resumeCover {
                        ResumeCoverFace(info: cover.info, art: cover.art, onTV: true)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .transition(.opacity)
                            .onAppear { EventLog.write("resume cover: on the TV") }
                    }
                    Group {   // at the top of the TV, inside what a TV's overscan may cut
                        if let unlocked = tv.unlocked {
                            AchievementBanner(name: unlocked.name, points: unlocked.points, onTV: true)
                                .onAppear { EventLog.write("achievement banner: on the TV") }
                        } else if let note = tv.eskillNote {
                            ESkillBanner(text: note, onTV: true)
                                .onAppear { EventLog.write("E.Skill banner: on the TV") }
                        }
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .frame(maxWidth: geo.size.width * 0.7)
                    .padding(.top, geo.size.height * 0.06)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                } else {
                    VStack(spacing: 14) {
                        Text("FF7Recomp")
                            .font(.system(size: 64, weight: .bold))
                        Text("Start the game on your \(Device.name) to play it here.")
                            .font(.system(size: 28))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .foregroundStyle(.white)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(.easeOut(duration: 0.35), value: tv.resumeCover == nil)
            .animation(.spring(duration: 0.4), value: tv.unlocked?.name)
            .animation(.spring(duration: 0.4), value: tv.eskillNote)
        }
        .ignoresSafeArea()
    }
}

/// The game's one view (FF7MetalView, with the CAMetalLayer the engine draws into). Whichever
/// MetalSurfaceView is on screen holds it: the play view's on the device, or the TV's.
@MainActor
enum GameSurface {
    static let view = FF7MetalView(frame: .zero)
    /// The TV's holder, while there is one.
    static weak var tvHost: SurfaceHost?
}

/// Shows the game's view (GameSurface) here, taking it from wherever it was.
struct MetalSurfaceView: UIViewRepresentable {
    /// The TV's (TVRootView), not the device's.
    var onTV = false
    var reflection = false
    var glowScale: CGFloat = 0

    func makeUIView(context: Context) -> SurfaceHost {
        let host = SurfaceHost()
        host.backgroundColor = .black
        if onTV { GameSurface.tvHost = host }
        return host
    }

    func updateUIView(_ host: SurfaceHost, context: Context) {
        // Only the side the picture belongs on takes the view, asked now: as the TV connects,
        // the device's holder is updated once more before SwiftUI removes it, and it used to
        // take the view back from the TV's and leave with it (a black TV).
        guard onTV == (TVScreen.shared.playsOnTV && !TVScreen.pretend) else { return }
        let view = GameSurface.view
        view.reflection = reflection
        view.glowScale = glowScale
        host.adopt(view)
    }

    static func dismantleUIView(_ host: SurfaceHost, coordinator: ()) {
        // only if it is still here: the other screen may have taken it already
        guard GameSurface.view.superview === host else { return }
        GameSurface.view.removeFromSuperview()
        // should the device's holder ever leave with the view while the picture belongs on the TV
        if TVScreen.shared.playsOnTV, !TVScreen.pretend, let tv = GameSurface.tvHost, tv !== host {
            EventLog.write("TV: the game's view handed back to it")
            tv.adopt(GameSurface.view)
        }
    }
}

final class SurfaceHost: UIView {
    func adopt(_ view: UIView) {
        guard view.superview !== self else { return }
        view.removeFromSuperview()
        view.frame = bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(view)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for v in subviews { v.frame = bounds }
    }
}

/// From iOS 27 the TV's scene comes only to a view controller that offers it (a scene accessory);
/// before that iOS connected it on its own (AppDelegate, Info.plist). The play view carries one
/// of these, so the game goes to the TV while it's open. Invisible, and takes no touches.
struct TVAccessory: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> TVAccessoryController { TVAccessoryController() }
    func updateUIViewController(_ controller: TVAccessoryController, context: Context) {}
    static func dismantleUIViewController(_ controller: TVAccessoryController, coordinator: ()) {
        controller.withdraw()
    }
}

final class TVAccessoryController: UIViewController {
    private var registration: AnyObject?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.isUserInteractionEnabled = false
        guard #available(iOS 27.0, *) else { return }
        let configuration = UISceneConfiguration(name: nil, sessionRole: .windowExternalDisplayNonInteractive)
        configuration.delegateClass = TVSceneDelegate.self
        registration = registerSceneAccessory(.externalNonInteractive(sceneConfiguration: configuration))
        EventLog.write("TV offered")
    }

    /// The play view closed: the TV goes back to mirroring.
    func withdraw() {
        guard #available(iOS 27.0, *), let offer = registration as? UISceneAccessoryRegistration else { return }
        unregisterSceneAccessory(offer)
        registration = nil
    }
}
