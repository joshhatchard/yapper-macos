import Carbon.HIToolbox
import Foundation
import Testing

@testable import Yapper

@Suite("PushToTalkShortcut")
struct PushToTalkShortcutTests {
    @Test(
        "any non-empty mix of modifiers and ordinary keys is a shortcut",
        arguments: [
            KeyChord(modifiers: [.function, .shift]),
            KeyChord(modifiers: [.function], keys: [.n]),
            KeyChord(modifiers: [.control, .option], keys: [.space]),
            KeyChord(keys: [.f5]),
            KeyChord(modifiers: [.rightOption]),
            KeyChord(modifiers: [.shift]),
            KeyChord(keys: [.a, .s]),
            KeyChord(modifiers: [.function, .shift], keys: [.k]),
            KeyChord(modifiers: Set(ModifierKey.allCases), keys: [.a, .s, .j, .k, .leftArrow]),
        ])
    func valid(chord: KeyChord) {
        #expect(PushToTalkShortcut(chord)?.chord == chord)
    }

    @Test(
        "an empty set, Esc, Caps Lock, or a modifier's key code as an ordinary key is rejected",
        arguments: [
            KeyChord.none,
            KeyChord(keys: [.escape]),
            KeyChord(modifiers: [.function], keys: [.escape]),
            KeyChord(keys: [.capsLock]),
            KeyChord(keys: [ModifierKey.rightOption.keyCode]),
        ])
    func invalid(chord: KeyChord) {
        #expect(PushToTalkShortcut(chord) == nil)
    }

    @Test("the default is fn + left Shift")
    func defaultIsFnShift() {
        #expect(PushToTalkShortcut.default.chord == KeyChord(modifiers: [.function, .shift]))
    }

    @Test(
        "names and keycaps list modifiers in Apple's order, then ordinary keys",
        arguments: [
            (KeyChord(modifiers: [.shift, .function]), "fn + Shift", ["fn", "⇧"]),
            (KeyChord(modifiers: [.function], keys: [.n]), "fn + N", ["fn", "N"]),
            (
                KeyChord(modifiers: [.option, .control], keys: [.space]), "Control + Option + Space",
                ["⌃", "⌥", "Space"]
            ),
            (KeyChord(keys: [.f5]), "F5", ["F5"]),
            (KeyChord(modifiers: [.rightOption]), "Right Option", ["Right ⌥"]),
            (KeyChord(keys: [.s, .a]), "A + S", ["A", "S"]),
            (KeyChord(modifiers: [.shift, .function], keys: [.k]), "fn + Shift + K", ["fn", "⇧", "K"]),
            (KeyChord(modifiers: [.command], keys: [.leftArrow]), "Command + ←", ["⌘", "←"]),
        ])
    func displayForms(chord: KeyChord, name: String, keycaps: [String]) throws {
        let shortcut = try #require(PushToTalkShortcut(chord))

        #expect(shortcut.displayName == name)
        #expect(shortcut.chord.keycaps == keycaps)
    }

    @Test(
        "only a single printable key with no modifier counts as a plain key",
        arguments: [
            (KeyChord(keys: [.n]), true),
            (KeyChord(keys: [.space]), true),
            (KeyChord(keys: [KeyCode(kVK_ANSI_1)]), true),
            (KeyChord(keys: [.f5]), false),
            (KeyChord(keys: [.leftArrow]), false),
            (KeyChord(keys: [.a, .s]), false),
            (KeyChord(modifiers: [.function], keys: [.n]), false),
            (KeyChord(modifiers: [.rightOption]), false),
        ])
    func singlePrintableKey(chord: KeyChord, expected: Bool) throws {
        #expect(try #require(PushToTalkShortcut(chord)).isSinglePrintableKey == expected)
    }

    @Test("encodes modifiers in display order and key codes ascending, and decodes back")
    func codableRoundTrip() throws {
        let shortcut = try #require(PushToTalkShortcut(modifiers: [.shift, .rightCommand, .control], keys: [.n, .a]))

        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys

        let data = try encoder.encode(shortcut)

        let json = #"{"keys":[0,45],"modifiers":["control","shift","rightCommand"]}"#
        #expect(String(decoding: data, as: UTF8.self) == json)
        #expect(try JSONDecoder().decode(PushToTalkShortcut.self, from: data) == shortcut)
    }

    @Test(
        "the older modifier-only array decodes as the same (left-hand) modifiers with no ordinary keys",
        arguments: [
            (#"["fn","shift"]"#, KeyChord(modifiers: [.function, .shift])),
            (#"["control","option","command"]"#, KeyChord(modifiers: [.control, .option, .command])),
            (#"["fn"]"#, KeyChord(modifiers: [.function])),
        ])
    func migratesLegacyArray(json: String, expected: KeyChord) throws {
        let shortcut = try JSONDecoder().decode(PushToTalkShortcut.self, from: Data(json.utf8))

        #expect(shortcut.chord == expected)
    }

    @Test(
        "stored data that is not a valid shortcut fails to decode",
        arguments: [
            "[]", #"["fn","hyper"]"#, #""fn""#, #"{"modifiers":[],"keys":[]}"#, #"{"modifiers":["fn"]}"#,
            #"{"modifiers":[],"keys":[53]}"#, #"{"modifiers":[],"keys":[70000]}"#,
        ])
    func invalidDataFails(json: String) {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(PushToTalkShortcut.self, from: Data(json.utf8))
        }
    }
}
