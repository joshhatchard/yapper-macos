/// User-facing text for the push-to-talk shortcut row and its recording flow. Pure, so the row stays
/// declarative. Key names and keycap labels come from `KeyChord` (`KeyNames`, `ModifierKey`).
enum ShortcutPresentation {
    static let title = "Push to talk"
    static let changeTitle = "Change…"
    static let recordingPrompt = "Hold your new shortcut…"
    /// Why Change… is disabled; the Input Monitoring permission row says how to fix it.
    static let changeUnavailableHelp = "Allow Input Monitoring to change the shortcut."

    /// Tooltip and accessibility label for the keycaps, e.g. "Hold fn + Shift to dictate."
    static func instruction(for shortcut: PushToTalkShortcut) -> String {
        "Hold \(shortcut.displayName) to dictate."
    }

    /// Inline warning for a single plain printable key (a letter, digit or Space), which still works but
    /// dictates every time it is pressed instead of typing; nil for every other shortcut.
    static func warning(for shortcut: PushToTalkShortcut) -> String? {
        shortcut.isSinglePrintableKey ? "Typing \(shortcut.displayName) will start dictation instead." : nil
    }
}
