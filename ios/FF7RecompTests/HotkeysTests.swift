import GameController
import XCTest
@testable import FF7Recomp

final class HotkeysTests: XCTestCase {
    private let l3 = HotkeyMap.Button(input: GCInputLeftThumbstickButton, name: "L3")
    private let r3 = HotkeyMap.Button(input: GCInputRightThumbstickButton, name: "R3")

    /// The commands of companion.cpp, as the status panel's buttons send them.
    func testCommands() {
        let expected: [Hotkey: Int32] = [.speed: 1, .save: 2, .load: 3, .battles: 4, .battlePlus: 5, .slow: 6]
        for action in Hotkey.allCases { XCTAssertEqual(action.command, expected[action], action.rawValue) }
    }

    func testMapKeepsItsButtons() {
        var map = HotkeyMap()
        XCTAssertEqual(map.json, "")
        map.set(l3, for: .speed)
        map.set(r3, for: .sideTray)
        XCTAssertEqual(HotkeyMap(json: map.json), map)
        map.set(nil, for: .speed)
        XCTAssertNil(map.buttons[.speed])
        XCTAssertEqual(map.buttons[.sideTray], r3)
    }

    func testAButtonDoesOneThing() {
        var map = HotkeyMap()
        map.set(l3, for: .speed)
        map.set(l3, for: .save)
        XCTAssertNil(map.buttons[.speed])
        XCTAssertEqual(map.action(of: l3.input), .save)
        map.set(r3, for: .save)
        XCTAssertNil(map.action(of: l3.input))
        map.set(r3, for: .save)
        XCTAssertEqual(map.buttons, [.save: r3])
    }

    func testDamagedSettings() {
        XCTAssertTrue(HotkeyMap(json: "").buttons.isEmpty)
        XCTAssertTrue(HotkeyMap(json: "{nonsense").buttons.isEmpty)
        // an action of a later version, one the game needs the button of, one button twice
        let json = """
        {"later":{"input":"Paddle 1","name":"P1"},"speed":{"input":"\(GCInputButtonMenu)","name":"Start"},
         "save":{"input":"Paddle 2","name":"P2"},"load":{"input":"Paddle 2","name":"P2"}}
        """
        XCTAssertEqual(HotkeyMap(json: json).buttons, [.save: .init(input: "Paddle 2", name: "P2")])
    }

    func testOncePerPress() {
        var presses = HotkeyPresses()
        XCTAssertEqual(presses.update([(.speed, 0), (.slow, 0)]), [])
        XCTAssertEqual(presses.update([(.speed, 1), (.slow, 0)]), [.speed])
        XCTAssertEqual(presses.update([(.speed, 1), (.slow, 1)]), [.slow])     // speed still held
        XCTAssertEqual(presses.update([(.speed, 0), (.slow, 1)]), [])
        XCTAssertEqual(presses.update([(.speed, 1), (.slow, 1)]), [.speed])
    }

    /// A trigger wavering halfway is one press.
    func testTriggerPressesOnce() {
        var presses = HotkeyPresses()
        let fired = [0.1, 0.3, 0.4, 0.3, 0.4, 1, 0.3, 0.5, 0.1, 0.2, 0.6].map { presses.update([(.save, Float($0))]).count }
        XCTAssertEqual(fired, [0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1])
    }

    // MARK: a made-up controller (GCController.withExtendedGamepad)

    private func gamepad() throws -> (GCController, GCExtendedGamepad) {
        let c = GCController.withExtendedGamepad()
        return (c, try XCTUnwrap(c.extendedGamepad))
    }

    /// Every button is known by one name, and found again by it; directions are the D-pad or nothing.
    func testButtonNames() throws {
        let (_, g) = try gamepad()
        XCTAssertEqual(HotkeyButtons.input(of: g.buttonX, on: g), GCInputButtonX)
        XCTAssertEqual(HotkeyButtons.input(of: g.leftTrigger, on: g), GCInputLeftTrigger)
        XCTAssertEqual(HotkeyButtons.input(of: g.buttonMenu, on: g), GCInputButtonMenu)
        XCTAssertEqual(HotkeyButtons.input(of: g.dpad, on: g), GCInputDirectionPad)
        XCTAssertEqual(HotkeyButtons.input(of: g.dpad.up, on: g), GCInputDirectionPad)
        XCTAssertNil(HotkeyButtons.input(of: g.leftThumbstick, on: g))
        XCTAssertNil(HotkeyButtons.input(of: g.leftThumbstick.up, on: g))
        for b in g.allButtons {
            guard let input = HotkeyButtons.input(of: b, on: g), input != GCInputDirectionPad else { continue }
            XCTAssertTrue(HotkeyButtons.button(input, on: g) === b, input)
        }
        XCTAssertEqual(HotkeyButtons.name(GCInputLeftThumbstickButton, nil), "L3")
        XCTAssertEqual(HotkeyButtons.name("Paddle 1", nil), "Paddle 1")
    }

    /// The game no longer gets a hotkey's button, trigger travel included; the rest goes through.
    func testTheGameDoesNotGetAHotkey() throws {
        let (_, g) = try gamepad()
        for b in [g.buttonX, g.buttonB, g.leftShoulder, g.leftTrigger, g.rightTrigger] { b.setValue(1) }
        let all = PadInput.state(g, nil)
        XCTAssertEqual(all.buttons, UInt16(FF7_PAD_X) | UInt16(FF7_PAD_B) | UInt16(FF7_PAD_LEFT_SHOULDER))
        XCTAssertEqual([all.lt, all.rt], [255, 255])

        var map = HotkeyMap()
        XCTAssertNil(PadInput.ControllerHotkeys(map, on: g))
        map.set(.init(input: GCInputButtonX, name: "X"), for: .speed)
        map.set(.init(input: GCInputLeftTrigger, name: "L2"), for: .save)
        let hotkeys = try XCTUnwrap(PadInput.ControllerHotkeys(map, on: g))
        let s = PadInput.state(g, hotkeys)
        XCTAssertEqual(s.buttons, UInt16(FF7_PAD_B) | UInt16(FF7_PAD_LEFT_SHOULDER))
        XCTAssertEqual([s.lt, s.rt], [0, 255])

        XCTAssertEqual(Set(hotkeys.pressed()), [.speed, .save])
        XCTAssertEqual(hotkeys.pressed(), [])          // held
        g.buttonX.setValue(0)
        XCTAssertEqual(hotkeys.pressed(), [])
        g.buttonX.setValue(1)
        XCTAssertEqual(hotkeys.pressed(), [.speed])
    }

    /// A button this controller lacks leaves its action without one.
    func testAButtonTheControllerLacks() throws {
        let (_, g) = try gamepad()
        var map = HotkeyMap()
        map.set(.init(input: "Button 99", name: "Button 99"), for: .speed)
        XCTAssertNil(PadInput.ControllerHotkeys(map, on: g))
        // one only some controllers have, found where there is one
        let paddle = try XCTUnwrap(g.buttons["Paddle 1"])
        let input = try XCTUnwrap(HotkeyButtons.input(of: paddle, on: g))      // it goes by several names
        XCTAssertTrue(HotkeyButtons.button(input, on: g) === paddle)
        map.set(.init(input: input, name: "Paddle"), for: .slow)
        let hotkeys = try XCTUnwrap(PadInput.ControllerHotkeys(map, on: g))
        paddle.setValue(1)
        XCTAssertEqual(hotkeys.pressed(), [.slow])
    }
}
