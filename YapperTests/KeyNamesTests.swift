import Carbon.HIToolbox
import Testing

@testable import Yapper

@Suite("KeyNames")
struct KeyNamesTests {
    @Test(
        "ordinary keys have readable names",
        arguments: [
            (kVK_ANSI_N, "N"), (kVK_ANSI_A, "A"), (kVK_ANSI_Z, "Z"), (kVK_ANSI_0, "0"), (kVK_ANSI_7, "7"),
            (kVK_Space, "Space"), (kVK_F1, "F1"), (kVK_F5, "F5"), (kVK_F20, "F20"), (kVK_LeftArrow, "←"),
            (kVK_RightArrow, "→"), (kVK_UpArrow, "↑"), (kVK_DownArrow, "↓"), (kVK_Return, "Return"),
            (kVK_Tab, "Tab"), (kVK_Delete, "Delete"), (kVK_ForwardDelete, "Forward Delete"), (kVK_Escape, "Esc"),
            (kVK_ANSI_Slash, "/"), (kVK_ANSI_Grave, "`"), (kVK_ANSI_Keypad5, "Keypad 5"),
            (kVK_ANSI_KeypadEnter, "Keypad Enter"), (kVK_Home, "Home"), (kVK_PageDown, "Page Down"),
        ])
    func names(code: Int, name: String) {
        #expect(KeyNames.name(KeyCode(code)) == name)
    }

    @Test("a key missing from the table is named by its code")
    func unknownKey() {
        #expect(KeyNames.name(KeyCode(kVK_VolumeUp)) == "Key 72")
    }

    @Test("every key code in the table appears once and none is a modifier")
    func tableIsConsistent() {
        let named = (0...127).map(KeyCode.init).filter { !KeyNames.name($0).hasPrefix("Key ") }

        #expect(Set(named.map(KeyNames.name)).count == named.count)
        #expect(named.allSatisfy { !$0.isModifier })
    }

    @Test(
        "modifier keys have names and keycap symbols, right-hand keys spelled out",
        arguments: [
            (ModifierKey.function, "fn", "fn"), (.control, "Control", "⌃"), (.rightControl, "Right Control", "Right ⌃"),
            (.option, "Option", "⌥"), (.rightOption, "Right Option", "Right ⌥"), (.shift, "Shift", "⇧"),
            (.rightShift, "Right Shift", "Right ⇧"), (.command, "Command", "⌘"),
            (.rightCommand, "Right Command", "Right ⌘"),
        ])
    func modifierNames(key: ModifierKey, name: String, symbol: String) {
        #expect(key.name == name)
        #expect(key.symbol == symbol)
        #expect(key.keyCode.isModifier)
    }

    @Test(
        "printable means it types a character on its own",
        arguments: [
            (kVK_ANSI_N, true), (kVK_ANSI_1, true), (kVK_Space, true), (kVK_ANSI_Comma, true),
            (kVK_ANSI_Keypad1, true), (kVK_F5, false), (kVK_LeftArrow, false), (kVK_Return, false),
            (kVK_Tab, false), (kVK_VolumeUp, false),
        ])
    func printable(code: Int, expected: Bool) {
        #expect(KeyNames.isPrintable(KeyCode(code)) == expected)
    }

    @Test("keys sort letters, digits, Space, arrows, F-keys, then unknown codes")
    func ordering() {
        let one = KeyCode(kVK_ANSI_1)
        let volumeUp = KeyCode(kVK_VolumeUp)
        let keys: Set<KeyCode> = [volumeUp, .f5, .leftArrow, .space, one, .s, .a]

        #expect(KeyNames.ordered(keys) == [.a, .s, one, .space, .leftArrow, .f5, volumeUp])
    }

    @Test("Esc, Caps Lock and modifier codes cannot be part of a shortcut; other keys can")
    func recordable() {
        #expect(!KeyCode.escape.isRecordable)
        #expect(!KeyCode.capsLock.isRecordable)
        #expect(ModifierKey.allCases.allSatisfy { !$0.keyCode.isRecordable })
        #expect([KeyCode.n, .space, .f5, .leftArrow].allSatisfy { $0.isRecordable })
    }
}
