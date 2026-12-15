import CoreGraphics

/// What the key event tap reports to the app. Built from an event's type, key code, autorepeat bit and
/// modifier flags only; never from the characters an event would type.
enum KeyTapEvent: Equatable, Sendable {
    case key(KeyInput)
    /// macOS disabled the tap (callback timeout or user input); it must be re-enabled.
    case disabled
}

/// How the tap is installed.
enum KeyTapMode: Equatable, Sendable {
    /// Active tap at the HID level, ahead of system shortcuts such as fn + N: it can swallow the shortcut's
    /// keys. macOS creates it only for a process trusted for Accessibility.
    case filtering
    /// Passive session tap: sees keys but cannot change or swallow anything. Needs Input Monitoring only.
    case listenOnly
}

struct KeyTapConfiguration: Equatable, Sendable {
    let location: CGEventTapLocation
    let placement: CGEventTapPlacement
    let options: CGEventTapOptions
}

extension ModifierKey {
    /// The side-agnostic flag (`maskShift` etc.) that is set while either side is down.
    var eventFlag: CGEventFlags {
        switch self {
        case .function: .maskSecondaryFn
        case .control, .rightControl: .maskControl
        case .option, .rightOption: .maskAlternate
        case .shift, .rightShift: .maskShift
        case .command, .rightCommand: .maskCommand
        }
    }

    /// The device-dependent bit for this side (`NX_DEVICE*KEYMASK` in IOLLEvent.h); fn has none.
    var sideFlag: CGEventFlags? {
        switch self {
        case .function: nil
        case .control: CGEventFlags(rawValue: 0x0000_0001)  // NX_DEVICELCTLKEYMASK
        case .rightControl: CGEventFlags(rawValue: 0x0000_2000)  // NX_DEVICERCTLKEYMASK
        case .option: CGEventFlags(rawValue: 0x0000_0020)  // NX_DEVICELALTKEYMASK
        case .rightOption: CGEventFlags(rawValue: 0x0000_0040)  // NX_DEVICERALTKEYMASK
        case .shift: CGEventFlags(rawValue: 0x0000_0002)  // NX_DEVICELSHIFTKEYMASK
        case .rightShift: CGEventFlags(rawValue: 0x0000_0004)  // NX_DEVICERSHIFTKEYMASK
        case .command: CGEventFlags(rawValue: 0x0000_0008)  // NX_DEVICELCMDKEYMASK
        case .rightCommand: CGEventFlags(rawValue: 0x0000_0010)  // NX_DEVICERCMDKEYMASK
        }
    }

    /// The modifier keys down according to `flags`. A side counts only while its side-agnostic flag is set
    /// too. If the flag is set but neither side bit is (synthetic events), the left key is assumed. Every
    /// other flag (Caps Lock, numeric pad, help) is ignored.
    static func held(in flags: CGEventFlags) -> Set<ModifierKey> {
        var held: Set<ModifierKey> = flags.contains(.maskSecondaryFn) ? [.function] : []
        let pairs: [(left: ModifierKey, right: ModifierKey)] = [
            (.control, .rightControl), (.option, .rightOption), (.shift, .rightShift), (.command, .rightCommand),
        ]
        for pair in pairs where flags.contains(pair.left.eventFlag) {
            let sides = [pair.left, pair.right].filter { $0.sideFlag.map(flags.contains) ?? false }
            held.formUnion(sides.isEmpty ? [pair.left] : sides)
        }
        return held
    }
}

/// Pure configuration and translation for the Core Graphics key tap.
enum KeyTapMapping {
    /// Modifier changes plus key down/up. Mouse, scroll and system-defined (media key) events are never seen.
    static let eventsOfInterest: CGEventMask =
        CGEventMask(1) << CGEventType.flagsChanged.rawValue
        | CGEventMask(1) << CGEventType.keyDown.rawValue
        | CGEventMask(1) << CGEventType.keyUp.rawValue

    static func configuration(for mode: KeyTapMode) -> KeyTapConfiguration {
        switch mode {
        case .filtering:
            KeyTapConfiguration(location: .cghidEventTap, placement: .headInsertEventTap, options: .defaultTap)
        case .listenOnly:
            KeyTapConfiguration(location: .cgSessionEventTap, placement: .tailAppendEventTap, options: .listenOnly)
        }
    }

    /// Translates one event. Reads the type, and for key events only the key code, the autorepeat bit and
    /// (for `flagsChanged`) the modifier flags. Modifier key codes in key events and out-of-range codes are
    /// dropped (nil), as is every other event type.
    static func event(type: CGEventType, keyCode: Int64, isAutorepeat: Bool, flags: CGEventFlags) -> KeyTapEvent? {
        switch type {
        case .flagsChanged:
            return .key(.modifiersChanged(ModifierKey.held(in: flags)))
        case .keyDown, .keyUp:
            guard let raw = UInt16(exactly: keyCode) else { return nil }
            let key = KeyCode(rawValue: raw)
            guard !key.isModifier else { return nil }
            if type == .keyUp { return .key(.keyUp(key)) }
            return .key(isAutorepeat ? .keyRepeat(key) : .keyDown(key))
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            return .disabled
        default:
            return nil
        }
    }
}
