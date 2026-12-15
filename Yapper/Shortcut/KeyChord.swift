import Carbon.HIToolbox

/// A physical key, identified by its macOS virtual key code (`kVK_*`). Key codes name a position on the
/// keyboard, not a character, so Yapper never learns what a key would type.
struct KeyCode: RawRepresentable, Hashable, Codable, Sendable {
    let rawValue: UInt16

    init(rawValue: UInt16) {
        self.rawValue = rawValue
    }

    /// For the `Int` `kVK_*` constants.
    init(_ code: Int) {
        self.init(rawValue: UInt16(code))
    }

    static let escape = KeyCode(kVK_Escape)
    static let capsLock = KeyCode(kVK_CapsLock)

    /// A modifier key (reported through flag changes, never as an ordinary key).
    var isModifier: Bool { ModifierKey.allCases.contains { $0.keyCode == self } }

    /// Can be part of a shortcut as an ordinary key. Modifiers are modelled as `ModifierKey`; Caps Lock is a
    /// toggle, not a held key; Esc is reserved for cancelling a recording.
    var isRecordable: Bool { !isModifier && self != .capsLock && self != .escape }
}

/// A modifier key. Left and right are different keys, so Right Option alone can be a shortcut while Left
/// Option keeps typing special characters. The unprefixed cases are the left-hand keys; their raw values
/// are what older builds stored for the side-agnostic modifiers, so stored shortcuts migrate as left keys.
/// Case order is Apple's display order (fn, Control, Option, Shift, Command), left before right.
enum ModifierKey: String, CaseIterable, Codable, Sendable {
    case function = "fn"
    case control
    case rightControl
    case option
    case rightOption
    case shift
    case rightShift
    case command
    case rightCommand

    var keyCode: KeyCode {
        switch self {
        case .function: KeyCode(kVK_Function)
        case .control: KeyCode(kVK_Control)
        case .rightControl: KeyCode(kVK_RightControl)
        case .option: KeyCode(kVK_Option)
        case .rightOption: KeyCode(kVK_RightOption)
        case .shift: KeyCode(kVK_Shift)
        case .rightShift: KeyCode(kVK_RightShift)
        case .command: KeyCode(kVK_Command)
        case .rightCommand: KeyCode(kVK_RightCommand)
        }
    }

    /// Spelled-out name, as in "fn + Shift" or "Right Option".
    var name: String {
        switch self {
        case .function: "fn"
        case .control: "Control"
        case .rightControl: "Right Control"
        case .option: "Option"
        case .rightOption: "Right Option"
        case .shift: "Shift"
        case .rightShift: "Right Shift"
        case .command: "Command"
        case .rightCommand: "Right Command"
        }
    }

    /// Keycap label, as printed on Mac keyboards and in menus.
    var symbol: String {
        switch self {
        case .function: "fn"
        case .control: "⌃"
        case .rightControl: "Right ⌃"
        case .option: "⌥"
        case .rightOption: "Right ⌥"
        case .shift: "⇧"
        case .rightShift: "Right ⇧"
        case .command: "⌘"
        case .rightCommand: "Right ⌘"
        }
    }
}

/// One change of keyboard state, as the event tap reports it. Carries key codes and modifier keys only.
enum KeyInput: Equatable, Sendable {
    /// The full set of modifier keys down after a modifier went down or up.
    case modifiersChanged(Set<ModifierKey>)
    case keyDown(KeyCode)
    /// An autorepeat key-down of a key that is already down.
    case keyRepeat(KeyCode)
    case keyUp(KeyCode)

    var isRepeat: Bool {
        if case .keyRepeat = self { return true }
        return false
    }
}

/// A set of keys: what is held right now, or what a shortcut consists of. Possibly empty.
struct KeyChord: Hashable, Sendable {
    var modifiers: Set<ModifierKey>
    /// Ordinary (non-modifier) keys.
    var keys: Set<KeyCode>

    init(modifiers: Set<ModifierKey> = [], keys: Set<KeyCode> = []) {
        self.modifiers = modifiers
        self.keys = keys
    }

    static let none = KeyChord()

    var isEmpty: Bool { modifiers.isEmpty && keys.isEmpty }

    func isSubset(of other: KeyChord) -> Bool {
        modifiers.isSubset(of: other.modifiers) && keys.isSubset(of: other.keys)
    }

    /// Updates the held keys for one input. Repeats change nothing.
    mutating func apply(_ input: KeyInput) {
        switch input {
        case .modifiersChanged(let down): modifiers = down
        case .keyDown(let key): keys.insert(key)
        case .keyRepeat: break
        case .keyUp(let key): keys.remove(key)
        }
    }

    /// Keycap labels: modifier symbols in Apple's order, then ordinary keys in `KeyNames` order,
    /// e.g. ["fn", "⇧", "K"].
    var keycaps: [String] { labels(modifier: \.symbol) }

    /// Spelled out in the same order, e.g. "fn + Shift", "Control + Option + Space", "F5".
    var displayName: String { labels(modifier: \.name).joined(separator: " + ") }

    private func labels(modifier label: (ModifierKey) -> String) -> [String] {
        ModifierKey.allCases.filter(modifiers.contains).map(label) + KeyNames.ordered(keys).map(KeyNames.name)
    }
}
