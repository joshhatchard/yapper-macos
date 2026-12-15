import Carbon.HIToolbox

/// Readable names for ordinary keys. A pure lookup table keyed by virtual key code; it never consults the
/// keyboard layout, so letters and punctuation are named by their US (ANSI) keycap. Modifier names live
/// on `ModifierKey`.
enum KeyNames {
    private struct Entry {
        let code: Int
        let name: String
        /// Types a character when pressed on its own (letters, digits, punctuation, Space, keypad digits).
        var isPrintable = false
    }

    /// Display order: letters, digits, punctuation, Space, editing keys, arrows, navigation, F-keys, keypad.
    private static let table: [Entry] = {
        let letters: [(Int, String)] = [
            (kVK_ANSI_A, "A"), (kVK_ANSI_B, "B"), (kVK_ANSI_C, "C"), (kVK_ANSI_D, "D"), (kVK_ANSI_E, "E"),
            (kVK_ANSI_F, "F"), (kVK_ANSI_G, "G"), (kVK_ANSI_H, "H"), (kVK_ANSI_I, "I"), (kVK_ANSI_J, "J"),
            (kVK_ANSI_K, "K"), (kVK_ANSI_L, "L"), (kVK_ANSI_M, "M"), (kVK_ANSI_N, "N"), (kVK_ANSI_O, "O"),
            (kVK_ANSI_P, "P"), (kVK_ANSI_Q, "Q"), (kVK_ANSI_R, "R"), (kVK_ANSI_S, "S"), (kVK_ANSI_T, "T"),
            (kVK_ANSI_U, "U"), (kVK_ANSI_V, "V"), (kVK_ANSI_W, "W"), (kVK_ANSI_X, "X"), (kVK_ANSI_Y, "Y"),
            (kVK_ANSI_Z, "Z"),
        ]
        let digits: [(Int, String)] = [
            (kVK_ANSI_0, "0"), (kVK_ANSI_1, "1"), (kVK_ANSI_2, "2"), (kVK_ANSI_3, "3"), (kVK_ANSI_4, "4"),
            (kVK_ANSI_5, "5"), (kVK_ANSI_6, "6"), (kVK_ANSI_7, "7"), (kVK_ANSI_8, "8"), (kVK_ANSI_9, "9"),
        ]
        let punctuation: [(Int, String)] = [
            (kVK_ANSI_Grave, "`"), (kVK_ANSI_Minus, "-"), (kVK_ANSI_Equal, "="), (kVK_ANSI_LeftBracket, "["),
            (kVK_ANSI_RightBracket, "]"), (kVK_ANSI_Backslash, "\\"), (kVK_ANSI_Semicolon, ";"),
            (kVK_ANSI_Quote, "'"), (kVK_ANSI_Comma, ","), (kVK_ANSI_Period, "."), (kVK_ANSI_Slash, "/"),
            (kVK_ISO_Section, "§"), (kVK_JIS_Yen, "¥"), (kVK_JIS_Underscore, "_"), (kVK_Space, "Space"),
        ]
        let control: [(Int, String)] = [
            (kVK_Return, "Return"), (kVK_Tab, "Tab"), (kVK_Delete, "Delete"), (kVK_ForwardDelete, "Forward Delete"),
            (kVK_Escape, "Esc"), (kVK_LeftArrow, "←"), (kVK_RightArrow, "→"), (kVK_UpArrow, "↑"),
            (kVK_DownArrow, "↓"), (kVK_Home, "Home"), (kVK_End, "End"), (kVK_PageUp, "Page Up"),
            (kVK_PageDown, "Page Down"), (kVK_Help, "Help"), (kVK_ContextualMenu, "Menu"), (kVK_JIS_Eisu, "英数"),
            (kVK_JIS_Kana, "かな"),
        ]
        let functionKeys: [(Int, String)] = [
            (kVK_F1, "F1"), (kVK_F2, "F2"), (kVK_F3, "F3"), (kVK_F4, "F4"), (kVK_F5, "F5"), (kVK_F6, "F6"),
            (kVK_F7, "F7"), (kVK_F8, "F8"), (kVK_F9, "F9"), (kVK_F10, "F10"), (kVK_F11, "F11"), (kVK_F12, "F12"),
            (kVK_F13, "F13"), (kVK_F14, "F14"), (kVK_F15, "F15"), (kVK_F16, "F16"), (kVK_F17, "F17"),
            (kVK_F18, "F18"), (kVK_F19, "F19"), (kVK_F20, "F20"),
        ]
        let keypadPrintable: [(Int, String)] = [
            (kVK_ANSI_Keypad0, "Keypad 0"), (kVK_ANSI_Keypad1, "Keypad 1"), (kVK_ANSI_Keypad2, "Keypad 2"),
            (kVK_ANSI_Keypad3, "Keypad 3"), (kVK_ANSI_Keypad4, "Keypad 4"), (kVK_ANSI_Keypad5, "Keypad 5"),
            (kVK_ANSI_Keypad6, "Keypad 6"), (kVK_ANSI_Keypad7, "Keypad 7"), (kVK_ANSI_Keypad8, "Keypad 8"),
            (kVK_ANSI_Keypad9, "Keypad 9"), (kVK_ANSI_KeypadDecimal, "Keypad ."),
            (kVK_ANSI_KeypadPlus, "Keypad +"), (kVK_ANSI_KeypadMinus, "Keypad -"),
            (kVK_ANSI_KeypadMultiply, "Keypad *"), (kVK_ANSI_KeypadDivide, "Keypad /"),
            (kVK_ANSI_KeypadEquals, "Keypad ="), (kVK_JIS_KeypadComma, "Keypad ,"),
        ]
        let keypadControl: [(Int, String)] = [
            (kVK_ANSI_KeypadEnter, "Keypad Enter"), (kVK_ANSI_KeypadClear, "Keypad Clear"),
        ]
        func entries(_ pairs: [(Int, String)], printable: Bool) -> [Entry] {
            pairs.map { Entry(code: $0.0, name: $0.1, isPrintable: printable) }
        }
        return entries(letters, printable: true) + entries(digits, printable: true)
            + entries(punctuation, printable: true) + entries(control, printable: false)
            + entries(functionKeys, printable: false) + entries(keypadPrintable, printable: true)
            + entries(keypadControl, printable: false)
    }()

    private static let index: [KeyCode: Int] = Dictionary(
        uniqueKeysWithValues: table.enumerated().map { (KeyCode($0.element.code), $0.offset) })

    /// "N", "Space", "F5", "←"; a key missing from the table is "Key <code>".
    static func name(_ key: KeyCode) -> String {
        index[key].map { table[$0].name } ?? "Key \(key.rawValue)"
    }

    static func isPrintable(_ key: KeyCode) -> Bool {
        index[key].map { table[$0].isPrintable } ?? false
    }

    /// `keys` in table order; keys missing from the table go last, by code.
    static func ordered(_ keys: Set<KeyCode>) -> [KeyCode] {
        keys.sorted { lhs, rhs in
            (index[lhs] ?? table.count + Int(lhs.rawValue)) < (index[rhs] ?? table.count + Int(rhs.rawValue))
        }
    }
}
