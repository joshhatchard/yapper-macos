/// Global push-to-talk input gated by Input Monitoring. Real implementation: `PushToTalkMonitor`
/// over `CoreGraphicsKeyTap` and `SystemInputMonitoringAuthorization`.
@MainActor
protocol ShortcutMonitoring: AnyObject {
    var isRunning: Bool { get }
    /// True while running with a filtering tap, so the shortcut's ordinary keys are kept from other apps.
    /// False when stopped or listen-only.
    var consumesKeys: Bool { get }
    /// Input Monitoring. Never prompts.
    func permissionStatus() -> PermissionStatus
    /// May show the system prompt. Call only from a user action. Returns the status afterwards.
    func requestPermission() -> PermissionStatus
    /// Starts delivering paired press/release events, replacing a running tap. Throws `.permissionDenied`
    /// without touching the OS when Input Monitoring is not authorized. With `consumingKeys` (pass it only
    /// when Accessibility is granted) it tries a filtering tap first and falls back to listen-only if macOS
    /// refuses it; `consumesKeys` says which one is running. `onFailure` reports a tap that stopped for good.
    func start(
        consumingKeys: Bool,
        onEvent: @escaping @MainActor (ShortcutEvent) -> Void,
        onFailure: @escaping @MainActor (ShortcutError) -> Void
    ) throws(ShortcutError)
    /// Stops events and any capture; emits a final `.released` if the gesture was held.
    func stop()
    /// Uses `shortcut` (initially `PushToTalkShortcut.default`) from the next key change on, whether
    /// running or not. A press of the old shortcut that is still held gets its `.released` first, so
    /// pairing holds across the change.
    func setShortcut(_ shortcut: PushToTalkShortcut)
    /// Suspends push-to-talk and hands key changes to `onInput` instead, for recording a new shortcut.
    /// While capturing, a filtering tap swallows every ordinary key pressed, so the keys being recorded
    /// trigger nothing else. Releases a held press first. Returns false (and does nothing) when not running.
    func beginCapture(onInput: @escaping @MainActor (CaptureInput) -> Void) -> Bool
    /// Ends a capture and resumes push-to-talk. Does nothing when not capturing.
    func endCapture()
}
