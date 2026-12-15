/// Thin seam over the Core Graphics event tap that watches the keyboard. Real: `CoreGraphicsKeyTap`.
/// Reports only `KeyTapEvent`s (key codes, modifier keys, or that macOS disabled the tap); never characters.
@MainActor
protocol KeyEventTapping: AnyObject {
    /// Installs and enables a tap in `mode`. Throws `.eventTapUnavailable` if macOS refuses it (a
    /// `.filtering` tap without Accessibility, for example). At most one tap is active; events arrive on the
    /// main thread. `onEvent` decides each event's fate; a `.listenOnly` tap passes everything regardless.
    func start(
        mode: KeyTapMode, onEvent: @escaping @MainActor (KeyTapEvent) -> KeyDisposition
    ) throws(ShortcutError)

    /// Re-enables the tap after a `.disabled` event. Returns false if it is still disabled.
    func reenable() -> Bool

    /// The modifier keys down now, plus whichever of `keys` are down now. Used to resynchronize after the tap
    /// was disabled. Only the given keys are queried.
    func currentKeys(among keys: Set<KeyCode>) -> KeyChord

    /// Disables and removes the tap. No events are delivered afterwards.
    func stop()
}
