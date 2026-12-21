import GameController
import SwiftUI

/// Settings > Controls > Controller hotkeys: one controller button each for what the status
/// panel's buttons do, and for the side tray. The game no longer gets a button used here
/// (PadInput leaves it out).
enum Hotkey: String, CaseIterable, Identifiable {
    case speed, slow, battles, battlePlus, save, load, sideTray

    var id: String { rawValue }

    var label: String {
        switch self {
        case .speed: return "Speed up"
        case .slow: return "Slow motion"
        case .battles: return "Random battles on/off"
        case .battlePlus: return "Battle+ on/off"
        case .save: return "Save state"
        case .load: return "Load state"
        case .sideTray: return "Open or close the side tray"
        }
    }

    /// companion.cpp's command, as the status panel's buttons send; nil: done by the play view.
    var command: Int32? {
        switch self {
        case .speed: return 1
        case .save: return 2
        case .load: return 3
        case .battles: return 4
        case .battlePlus: return 5
        case .slow: return 6
        case .sideTray: return nil
        }
    }

    /// Posted on the main queue for `sideTray` (GameHostView, which knows whether there is one).
    static let sideTrayPressed = Notification.Name("ff7.hotkey.sideTray")
}

/// Which button does what, kept as JSON under `key`: action -> the button.
struct HotkeyMap: Equatable {
    static let key = "ff7.hotkeys"

    /// A controller button: Game Controller's name for it ("Left Thumbstick Button"), and what to
    /// call it in Settings while no controller is connected.
    struct Button: Codable, Equatable {
        var input: String
        var name: String
    }

    private(set) var buttons: [Hotkey: Button] = [:]

    init() {}

    /// A damaged or unknown entry is left out, and so is a button the game can't do without.
    init(json: String) {
        guard let raw = try? JSONDecoder().decode([String: Button].self, from: Data(json.utf8)) else { return }
        for action in Hotkey.allCases {
            guard let b = raw[action.rawValue], !b.input.isEmpty, HotkeyButtons.reserved[b.input] == nil,
                  self.action(of: b.input) == nil else { continue }
            buttons[action] = b
        }
    }

    var json: String {
        guard !buttons.isEmpty else { return "" }
        let raw = Dictionary(uniqueKeysWithValues: buttons.map { ($0.key.rawValue, $0.value) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(raw)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    func action(of input: String) -> Hotkey? { buttons.first { $0.value.input == input }?.key }

    /// Gives the action this button (nil: none). A button does one thing: it leaves the action it had.
    mutating func set(_ button: Button?, for action: Hotkey) {
        if let button, let had = self.action(of: button.input) { buttons[had] = nil }
        buttons[action] = button
    }

    static var current: HotkeyMap { HotkeyMap(json: UserDefaults.standard.string(forKey: key) ?? "") }
}

/// Turns the hotkey buttons' values into presses: once as a button goes down, not while it is held.
struct HotkeyPresses {
    private var down: Set<Hotkey> = []

    /// The actions whose button went down since the last call. A trigger moves through every value on
    /// its way, so it counts from about a third and must come well back before it counts again.
    mutating func update(_ values: [(Hotkey, Float)]) -> [Hotkey] {
        var pressed: [Hotkey] = []
        for (action, value) in values {
            if down.contains(action) {
                if value < 0.15 { down.remove(action) }
            } else if value > 0.35 {
                down.insert(action)
                pressed.append(action)
            }
        }
        return pressed
    }
}

/// A controller's buttons by Game Controller's names.
enum HotkeyButtons {
    /// The game or iOS can't do without these: moving, OK, Back, Start, Select (which also makes the
    /// save state combinations), and the Home button, which is iOS's.
    static let reserved: [String: String] = [
        GCInputDirectionPad: "The D-pad",
        GCInputButtonA: "Back", GCInputButtonB: "OK",
        GCInputButtonMenu: "Start", GCInputButtonOptions: "Select",
        GCInputButtonHome: "Home",
    ]

    /// This button's name to keep. The game's own buttons by their one well-known name, whatever
    /// else the controller calls them; the rest (paddles, Share, a touchpad's click) as the
    /// controller lists them. nil: not a button of its own (a stick's or the D-pad's direction is
    /// `GCInputDirectionPad`).
    static func input(of element: GCControllerElement, on profile: GCPhysicalInputProfile) -> String? {
        if let g = profile as? GCExtendedGamepad {
            if element === g.dpad || element.collection === g.dpad { return GCInputDirectionPad }
            if let known = known(g).first(where: { $0.0 === element }) { return known.1 }
        }
        guard element is GCControllerButtonInput, !(element.collection is GCControllerDirectionPad) else { return nil }
        return profile.buttons.filter { $0.value === element }.keys.min()
    }

    static func button(_ input: String, on profile: GCPhysicalInputProfile) -> GCControllerButtonInput? {
        if let g = profile as? GCExtendedGamepad, let known = known(g).first(where: { $0.1 == input }) { return known.0 }
        return profile.buttons[input]
    }

    private static func known(_ g: GCExtendedGamepad) -> [(GCControllerButtonInput, String)] {
        let all: [(GCControllerButtonInput?, String)] = [
            (g.buttonA, GCInputButtonA), (g.buttonB, GCInputButtonB), (g.buttonX, GCInputButtonX), (g.buttonY, GCInputButtonY),
            (g.leftShoulder, GCInputLeftShoulder), (g.rightShoulder, GCInputRightShoulder),
            (g.leftTrigger, GCInputLeftTrigger), (g.rightTrigger, GCInputRightTrigger),
            (g.leftThumbstickButton, GCInputLeftThumbstickButton), (g.rightThumbstickButton, GCInputRightThumbstickButton),
            (g.buttonMenu, GCInputButtonMenu), (g.buttonOptions, GCInputButtonOptions), (g.buttonHome, GCInputButtonHome),
        ]
        return all.compactMap { button, name in button.map { ($0, name) } }
    }

    /// What Settings calls it: L1 to R3 as in the rest of the app, else the controller's own name.
    static func name(_ input: String, _ element: GCControllerElement?) -> String {
        switch input {
        case GCInputLeftShoulder: return "L1"
        case GCInputRightShoulder: return "R1"
        case GCInputLeftTrigger: return "L2"
        case GCInputRightTrigger: return "R2"
        case GCInputLeftThumbstickButton: return "L3"
        case GCInputRightThumbstickButton: return "R3"
        default: return element?.localizedName ?? input
        }
    }
}

// MARK: Settings

/// Settings > Controls > Controller hotkeys.
struct HotkeysView: View {
    @AppStorage(HotkeyMap.key) private var json = ""
    @State private var choosing: Hotkey?

    var body: some View {
        let map = HotkeyMap(json: json)
        Form {
            Section {
                ForEach(Hotkey.allCases) { action in
                    Button { choosing = action } label: {
                        LabeledContent {
                            Text(map.buttons[action]?.name ?? "None")
                        } label: {
                            Text(action.label).foregroundStyle(Color.primary)
                        }
                    }
                }
            } footer: {
                Text("Tap one, then press the controller button to use for it. The game no longer gets a button used here, and each button does one thing. L3 and R3 (pressing a stick in) do nothing else in the game, so they're good ones to start with.")
            }
            Section {
                Button("Remove all", role: .destructive) { json = "" }
                    .disabled(map.buttons.isEmpty)
            }
        }
        .navigationTitle("Controller hotkeys")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $choosing) { action in
            HotkeyCaptureView(action: action, map: map) { button in
                var m = map
                m.set(button, for: action)
                json = m.json
            }
        }
    }
}

/// Waits for the button to use for one action.
private struct HotkeyCaptureView: View {
    let action: Hotkey
    let map: HotkeyMap
    let set: (HotkeyMap.Button?) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var listener = HotkeyListener()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "gamecontroller")
                            .font(.largeTitle)
                            .foregroundStyle(.tint)
                        Text(listener.connected ? "Press the button to use for this." : "Connect a game controller first.")
                            .font(.headline)
                        if let needed = listener.refused {
                            Text("\(needed) can't be a hotkey. Press another button.")
                                .foregroundStyle(.orange)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                } footer: {
                    Text("Any button except the D-pad, OK, Back, Start, Select and Home.")
                }
                if let button = map.buttons[action] {
                    Section {
                        LabeledContent("Now", value: button.name)
                        Button("Remove", role: .destructive) { set(nil); dismiss() }
                    }
                }
            }
            .navigationTitle(action.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            listener.start { set($0); dismiss() }
        }
        .onDisappear { listener.stop() }
    }
}

/// Listens to every connected controller for the capture sheet (the play view isn't open then, so
/// PadInput isn't using them).
@MainActor
final class HotkeyListener: ObservableObject {
    @Published private(set) var connected = false
    /// The last button pressed that can't be a hotkey.
    @Published private(set) var refused: String?
    private var observers: [NSObjectProtocol] = []
    private var gestures: [(GCControllerElement, GCControllerElement.SystemGestureState)] = []
    private var picked: ((HotkeyMap.Button) -> Void)?

    func start(_ picked: @escaping (HotkeyMap.Button) -> Void) {
        stop()
        self.picked = picked
        for name in [Notification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.listen() }
            })
        }
        listen()
    }

    func stop() {
        picked = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        GCController.controllers().forEach { $0.physicalInputProfile.valueDidChangeHandler = nil }
        gestures.forEach { $0.0.preferredSystemGestureState = $0.1 }
        gestures = []
    }

    private func listen() {
        let pads = GCController.controllers().filter { $0.extendedGamepad != nil }
        connected = !pads.isEmpty
        for pad in pads {
            let profile = pad.physicalInputProfile
            pad.handlerQueue = .main
            // a Share button would take a screenshot instead of answering here
            for b in profile.allButtons where b.isBoundToSystemGesture && b.preferredSystemGestureState != .disabled {
                gestures.append((b, b.preferredSystemGestureState))
                b.preferredSystemGestureState = .disabled
            }
            profile.valueDidChangeHandler = { [weak self] profile, element in
                MainActor.assumeIsolated { self?.changed(element, on: profile) }
            }
        }
    }

    private func changed(_ element: GCControllerElement, on profile: GCPhysicalInputProfile) {
        guard let picked, let input = HotkeyButtons.input(of: element, on: profile) else { return }
        if input == GCInputDirectionPad {
            refused = HotkeyButtons.reserved[input]
        } else if let button = element as? GCControllerButtonInput, button.value > 0.35 {
            if let game = HotkeyButtons.reserved[input] {
                refused = game
            } else {
                self.picked = nil
                picked(.init(input: input, name: HotkeyButtons.name(input, button)))
            }
        }
    }
}
