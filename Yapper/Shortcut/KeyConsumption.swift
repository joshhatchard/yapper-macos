/// What an active event tap does with one key event.
enum KeyDisposition: Equatable, Sendable {
    /// Deliver the event unchanged.
    case pass
    /// Drop it, so no app and no system shortcut sees it.
    case consume
}

/// Which ordinary keys Yapper is using right now and therefore keeps from other apps.
enum KeyClaim: Equatable, Sendable {
    case none
    /// The held push-to-talk shortcut's ordinary keys.
    case keys(Set<KeyCode>)
    /// Every ordinary key, while a new shortcut is being recorded.
    case all

    func covers(_ key: KeyCode) -> Bool {
        switch self {
        case .none: false
        case .keys(let keys): keys.contains(key)
        case .all: true
        }
    }
}

/// Decides, per key event, whether an active tap swallows it. Pure.
///
/// - Modifier changes always pass, so the system's modifier state never goes wrong.
/// - A key-down of a claimed key is swallowed, and so are that key's autorepeats and its key-up, even if
///   the claim ends in between (the shortcut was released or changed). Apps never see half a keystroke.
/// - Autorepeats of a claimed key are swallowed even when its first key-down got through (it was pressed
///   before the shortcut was complete); that key's key-up passes, to pair the key-down apps already saw.
/// - Everything else passes. Nothing outside the claim is ever swallowed.
struct KeyConsumption: Equatable, Sendable {
    /// Keys whose key-down was swallowed and whose key-up has not arrived yet.
    private(set) var swallowed: Set<KeyCode> = []

    mutating func disposition(for input: KeyInput, claim: KeyClaim) -> KeyDisposition {
        switch input {
        case .modifiersChanged:
            return .pass
        case .keyDown(let key):
            guard claim.covers(key) else { return .pass }
            swallowed.insert(key)
            return .consume
        case .keyRepeat(let key):
            return swallowed.contains(key) || claim.covers(key) ? .consume : .pass
        case .keyUp(let key):
            return swallowed.remove(key) != nil ? .consume : .pass
        }
    }

    /// Forgets swallowed keys that are no longer down, after their key-ups were missed (the tap was off).
    /// Otherwise the next, unclaimed, press of that key would reach apps without its key-up.
    mutating func forgetReleased(stillDown: Set<KeyCode>) {
        swallowed.formIntersection(stillDown)
    }
}
