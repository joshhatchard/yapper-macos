/// Push-to-talk gesture: hold the configured shortcut.
///
/// Matching rule:
/// - Press once when the held modifiers are exactly the shortcut's modifiers and every ordinary key of the
///   shortcut is down. So a larger modifier chord, such as an app's ⌃⌥⌘ shortcut, never fires a ⌃⌥
///   push-to-talk, and Shift + A never fires a shortcut of A alone. Ordinary keys outside the shortcut
///   do not block a press: a key-up can go unseen (Secure Input hides key events from taps), and one lost
///   key-up must not disable push-to-talk until that key is pressed again.
/// - Once pressed, extra keys (modifiers or not) are ignored, and the gesture releases once as soon as any
///   key of the shortcut goes up.
/// Inputs that do not change that answer emit nothing.
struct PushToTalkGesture: Sendable {
    private(set) var shortcut: PushToTalkShortcut
    private(set) var isHeld = false

    init(shortcut: PushToTalkShortcut) {
        self.shortcut = shortcut
    }

    /// Evaluates the keys held now.
    mutating func update(_ held: KeyChord) -> ShortcutEvent? {
        let down =
            isHeld
            ? shortcut.chord.isSubset(of: held)
            : held.modifiers == shortcut.modifiers && shortcut.keys.isSubset(of: held.keys)
        guard down != isHeld else { return nil }
        isHeld = down
        return down ? .pressed : .released
    }

    /// Forgets the held state; returns `.released` if a press was outstanding, so every press is paired.
    mutating func reset() -> ShortcutEvent? {
        guard isHeld else { return nil }
        isHeld = false
        return .released
    }

    /// Switches to `shortcut`, releasing an outstanding press first (see `reset()`). The new shortcut
    /// presses only on a later input, so keys already down never start a session by themselves.
    mutating func change(to shortcut: PushToTalkShortcut) -> ShortcutEvent? {
        let edge = reset()
        self.shortcut = shortcut
        return edge
    }
}
