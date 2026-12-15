/// The push-to-talk shortcut: any non-empty set of keys held together, mixing modifiers and ordinary keys
/// (fn + Shift, fn + N, Control + Option + Space, F5, Right Option, A + S, ...).
///
/// Ordinary keys must be recordable (`KeyCode.isRecordable`: no modifier codes, Caps Lock or Esc).
/// Encoded as `{"modifiers":["fn","shift"],"keys":[45]}` (modifiers in display order, key codes ascending).
/// Older builds stored a plain array of modifier names (`["fn","shift"]`); that still decodes, as the same
/// modifiers with no ordinary keys.
struct PushToTalkShortcut: Hashable, Sendable {
    let chord: KeyChord

    /// nil for an empty chord or one with an unrecordable key.
    init?(_ chord: KeyChord) {
        guard !chord.isEmpty, chord.keys.allSatisfy(\.isRecordable) else { return nil }
        self.chord = chord
    }

    init?(modifiers: Set<ModifierKey> = [], keys: Set<KeyCode> = []) {
        self.init(KeyChord(modifiers: modifiers, keys: keys))
    }

    /// Hold fn (Globe) + Shift. Used until the user records another shortcut.
    static let `default` = PushToTalkShortcut(modifiers: [.function, .shift])!

    var modifiers: Set<ModifierKey> { chord.modifiers }
    /// Ordinary keys; these are the only keys an active tap may swallow (see `KeyConsumption`).
    var keys: Set<KeyCode> { chord.keys }

    /// Spelled out, e.g. "fn + Shift" or "Control + Option + Space".
    var displayName: String { chord.displayName }

    /// A single printable key with no modifier (a letter, digit, punctuation or Space). Allowed, but every
    /// press of it dictates instead of typing.
    var isSinglePrintableKey: Bool {
        guard modifiers.isEmpty, keys.count == 1, let key = keys.first else { return false }
        return KeyNames.isPrintable(key)
    }
}

extension PushToTalkShortcut: Codable {
    private enum CodingKeys: String, CodingKey {
        case modifiers
        case keys
    }

    init(from decoder: any Decoder) throws {
        let chord: KeyChord
        if let legacyModifiers = try? decoder.singleValueContainer().decode([ModifierKey].self) {
            chord = KeyChord(modifiers: Set(legacyModifiers))
        } else {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            chord = KeyChord(
                modifiers: Set(try container.decode([ModifierKey].self, forKey: .modifiers)),
                keys: Set(try container.decode([KeyCode].self, forKey: .keys)))
        }
        guard let shortcut = PushToTalkShortcut(chord) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Not a valid push-to-talk shortcut"))
        }
        self = shortcut
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ModifierKey.allCases.filter(modifiers.contains), forKey: .modifiers)
        try container.encode(keys.sorted { $0.rawValue < $1.rawValue }, forKey: .keys)
    }
}
