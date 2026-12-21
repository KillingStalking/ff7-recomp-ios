import Foundation
import GameController

/// The game's one XInput-style pad (ff7_platform_set_pad), fed by the on-screen pad and any
/// connected game controller at once: buttons are OR-ed; sticks and triggers come from the
/// controller. A controller button used as a hotkey (Hotkeys.swift) does its own action instead.
final class PadInput {
    static let shared = PadInput()

    private let lock = NSLock()
    private var touchButtons: UInt16 = 0
    private var tapButtons: UInt16 = 0
    private var pad = ControllerState()
    /// The cover over "pick up where you left off" is up: hotkeys wait (GameHostView; main thread).
    var hotkeysOff = false
    private var observers: [NSObjectProtocol] = []

    struct ControllerState: Equatable {
        var buttons: UInt16 = 0
        var lt: UInt8 = 0, rt: UInt8 = 0
        var lx: Int16 = 0, ly: Int16 = 0, rx: Int16 = 0, ry: Int16 = 0
    }

    // MARK: touch

    /// The on-screen pad's buttons under the fingers. Goes to the engine at once; the engine
    /// keeps every tap visible for a game frame (ff7_platform_set_pad), so none is lost.
    func setTouchButtons(_ buttons: UInt16) {
        lock.lock(); touchButtons = buttons; lock.unlock()
        push()
    }

    /// A short press (the status panel's Menu button): held 150 ms, long enough for the game,
    /// which reads the pad once per frame.
    func tap(_ bit: UInt16) {
        lock.lock(); tapButtons |= bit; lock.unlock()
        push()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [self] in
            lock.lock(); tapButtons &= ~bit; lock.unlock()
            push()
        }
    }

    // MARK: game controllers

    /// Starts listening for controllers (idempotent). Call while the play view is up.
    func startControllers() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] note in
            if let controller = note.object as? GCController { self?.attach(controller) }
        })
        observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] note in
            // its handlers hold on to its own buttons (ControllerHotkeys)
            (note.object as? GCController)?.extendedGamepad?.valueChangedHandler = nil
            (note.object as? GCController)?.extendedGamepad?.valueDidChangeHandler = nil
            self?.controllerChanged(nil)
        })
        GCController.controllers().forEach(attach)
        GCController.startWirelessControllerDiscovery {}
    }

    func stopControllers() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        GCController.stopWirelessControllerDiscovery()
        GCController.controllers().forEach {
            $0.extendedGamepad?.valueChangedHandler = nil
            $0.extendedGamepad?.valueDidChangeHandler = nil
        }
        lock.lock(); pad = ControllerState(); touchButtons = 0; lock.unlock()
        push()
    }

    /// Controller events arrive here instead of on the main thread, which is busy drawing the
    /// play view and the status panel: a press reaches the engine without waiting for it.
    private let controllerQueue = DispatchQueue(label: "ff7.controller", qos: .userInteractive)

    private func attach(_ controller: GCController) {
        controller.handlerQueue = controllerQueue
        guard let gamepad = controller.extendedGamepad else { return }
        let hotkeys = ControllerHotkeys(HotkeyMap.current, on: gamepad)
        gamepad.valueChangedHandler = { [weak self] gamepad, _ in self?.controllerChanged(gamepad, hotkeys) }
        // paddles, Share and the like are not part of the extended gamepad, so its handler may not
        // tell of them; only with a hotkey set, as it repeats the changes the other one reports
        gamepad.valueDidChangeHandler = hotkeys == nil ? nil : { [weak self] profile, _ in
            self?.controllerChanged(profile as? GCExtendedGamepad, hotkeys)
        }
        controllerChanged(gamepad, hotkeys, fire: false)     // one held down as it connects is no press
    }

    /// One controller's hotkey buttons, and which are down.
    final class ControllerHotkeys {
        private let buttons: [(action: Hotkey, button: GCControllerButtonInput)]
        private var presses = HotkeyPresses()
        private let lock = NSLock()

        /// nil: no hotkey has a button on this controller.
        init?(_ map: HotkeyMap, on gamepad: GCExtendedGamepad) {
            buttons = map.buttons.compactMap { action, b in
                HotkeyButtons.button(b.input, on: gamepad).map { (action, $0) }
            }
            guard !buttons.isEmpty else { return nil }
            // a Share button's press goes to its hotkey, not to an iOS screenshot
            for (_, b) in buttons where b.isBoundToSystemGesture { b.preferredSystemGestureState = .disabled }
        }

        func owns(_ button: GCControllerButtonInput) -> Bool { buttons.contains { $0.button === button } }

        func pressed() -> [Hotkey] {
            lock.lock(); defer { lock.unlock() }
            return presses.update(buttons.map { ($0.action, $0.button.value) })
        }
    }

    /// As the status panel's buttons: only once the game is going, and not while it is paused. On
    /// the main thread, as those are.
    private func run(_ action: Hotkey) {
        DispatchQueue.main.async { [self] in
            guard !hotkeysOff, ff7_platform_paused() == 0 else { return }
            if let command = action.command {
                guard CompanionSnapshot.read().ready == 1 else { return }
                ff7_ios_companion_command(command)
            } else {
                NotificationCenter.default.post(name: Hotkey.sideTrayPressed, object: nil)
            }
            EventLog.write("hotkey: \(action.rawValue)")
        }
    }

    private func controllerChanged(_ gamepad: GCExtendedGamepad?, _ hotkeys: ControllerHotkeys? = nil, fire: Bool = true) {
        let s = Self.state(gamepad, hotkeys)
        lock.lock(); pad = s; lock.unlock()
        push()
        if let pressed = hotkeys?.pressed(), fire { pressed.forEach(run) }
    }

    /// What the game gets from the controller: everything but the hotkeys' buttons.
    static func state(_ gamepad: GCExtendedGamepad?, _ hotkeys: ControllerHotkeys?) -> ControllerState {
        var s = ControllerState()
        if let g = gamepad {
            // Apple's face-button names are positional, like XInput's: A bottom, B right, X left, Y top.
            let map: [(GCControllerButtonInput, UInt16)] = [
                (g.dpad.up, UInt16(FF7_PAD_DPAD_UP)), (g.dpad.down, UInt16(FF7_PAD_DPAD_DOWN)),
                (g.dpad.left, UInt16(FF7_PAD_DPAD_LEFT)), (g.dpad.right, UInt16(FF7_PAD_DPAD_RIGHT)),
                (g.buttonA, UInt16(FF7_PAD_A)), (g.buttonB, UInt16(FF7_PAD_B)),
                (g.buttonX, UInt16(FF7_PAD_X)), (g.buttonY, UInt16(FF7_PAD_Y)),
                (g.leftShoulder, UInt16(FF7_PAD_LEFT_SHOULDER)),
                (g.rightShoulder, UInt16(FF7_PAD_RIGHT_SHOULDER)),
                (g.buttonMenu, UInt16(FF7_PAD_START)),
            ]
            for (button, bit) in map where button.isPressed && hotkeys?.owns(button) != true { s.buttons |= bit }
            if g.buttonOptions?.isPressed == true { s.buttons |= UInt16(FF7_PAD_BACK) }
            s.lt = hotkeys?.owns(g.leftTrigger) == true ? 0 : trigger(g.leftTrigger.value)
            s.rt = hotkeys?.owns(g.rightTrigger) == true ? 0 : trigger(g.rightTrigger.value)
            s.lx = axis(g.leftThumbstick.xAxis.value)
            s.ly = axis(g.leftThumbstick.yAxis.value)
            s.rx = axis(g.rightThumbstick.xAxis.value)
            s.ry = axis(g.rightThumbstick.yAxis.value)
        }
        return s
    }

    private static func trigger(_ v: Float) -> UInt8 { UInt8(clamping: Int((v * 255).rounded())) }
    private static func axis(_ v: Float) -> Int16 { Int16(clamping: Int((v * 32767).rounded())) }   // up is +, as XInput

    // MARK: output

    private func push() {
        lock.lock()
        let touch = touchButtons | tapButtons, c = pad
        lock.unlock()
        let buttons = touch | c.buttons
        // D-pad presses stay button bits only: FFNx turns them into the game's directions
        // (dpad_up etc.), so the touch pad needs no faked stick. Sticks and triggers come only
        // from a real controller.
        EngineBridge.setPad(buttons: buttons, lt: c.lt, rt: c.rt, lx: c.lx, ly: c.ly, rx: c.rx, ry: c.ry)
    }
}
