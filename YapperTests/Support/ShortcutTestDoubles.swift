import Carbon.HIToolbox

@testable import Yapper

/// Virtual key codes used across the shortcut tests.
extension KeyCode {
    static let a = KeyCode(kVK_ANSI_A)
    static let s = KeyCode(kVK_ANSI_S)
    static let j = KeyCode(kVK_ANSI_J)
    static let k = KeyCode(kVK_ANSI_K)
    static let n = KeyCode(kVK_ANSI_N)
    static let space = KeyCode(kVK_Space)
    static let f5 = KeyCode(kVK_F5)
    static let leftArrow = KeyCode(kVK_LeftArrow)
}

/// Stands in for the Core Graphics event tap. Tests deliver tap events with `hold`, `press`, `release`
/// and `send`, which return what happens to the event (nil when no handler is installed). Like the real tap,
/// a listen-only tap passes every event whatever the handler decides.
@MainActor
final class FakeKeyTap: KeyEventTapping {
    /// Refuses every start.
    var startError: ShortcutError?
    /// Refuses only filtering taps, like macOS without Accessibility.
    var refusesFiltering = false
    var reenableSucceeds = true
    /// The real keyboard state, reported by `currentKeys(among:)`. The helpers below keep it in sync.
    var current = KeyChord.none

    /// Every successfully installed tap's mode, in order.
    private(set) var startedModes: [KeyTapMode] = []
    private(set) var startAttempts = 0
    private(set) var stopCount = 0
    private(set) var reenableCount = 0
    private(set) var isInstalled = false
    /// The keys passed to each `currentKeys(among:)` query.
    private(set) var queriedKeys: [Set<KeyCode>] = []
    /// Kept after `stop()` so tests can simulate a late OS callback.
    private(set) var handler: (@MainActor (KeyTapEvent) -> KeyDisposition)?

    var startCount: Int { startedModes.count }
    var mode: KeyTapMode? { isInstalled ? startedModes.last : nil }

    func start(
        mode: KeyTapMode, onEvent: @escaping @MainActor (KeyTapEvent) -> KeyDisposition
    ) throws(ShortcutError) {
        startAttempts += 1
        if let startError { throw startError }
        if mode == .filtering, refusesFiltering { throw .eventTapUnavailable }
        startedModes.append(mode)
        isInstalled = true
        handler = onEvent
    }

    func reenable() -> Bool {
        reenableCount += 1
        return reenableSucceeds
    }

    func currentKeys(among keys: Set<KeyCode>) -> KeyChord {
        queriedKeys.append(keys)
        return KeyChord(modifiers: current.modifiers, keys: current.keys.intersection(keys))
    }

    func stop() {
        stopCount += 1
        isInstalled = false
    }

    @discardableResult
    func send(_ event: KeyTapEvent) -> KeyDisposition? {
        guard let disposition = handler?(event) else { return nil }
        return mode == .listenOnly ? .pass : disposition
    }

    /// A flagsChanged event in which exactly `modifiers` are down.
    @discardableResult
    func hold(_ modifiers: Set<ModifierKey>) -> KeyDisposition? {
        current.modifiers = modifiers
        return send(.key(.modifiersChanged(modifiers)))
    }

    @discardableResult
    func press(_ key: KeyCode) -> KeyDisposition? {
        current.keys.insert(key)
        return send(.key(.keyDown(key)))
    }

    @discardableResult
    func repeatKey(_ key: KeyCode) -> KeyDisposition? {
        send(.key(.keyRepeat(key)))
    }

    @discardableResult
    func release(_ key: KeyCode) -> KeyDisposition? {
        current.keys.remove(key)
        return send(.key(.keyUp(key)))
    }
}

/// Input Monitoring permission double. `afterRequest` is what the user answers in the system prompt.
@MainActor
final class FakeInputMonitoringAuthorization: InputMonitoringAuthorizing {
    var current: PermissionStatus = .authorized
    var afterRequest: PermissionStatus?

    private(set) var requestCount = 0

    func status() -> PermissionStatus { current }

    func request() {
        requestCount += 1
        if let afterRequest { current = afterRequest }
    }
}

/// Collects events, failures and capture inputs emitted by a monitor.
@MainActor
final class ShortcutEventRecorder {
    private(set) var events: [ShortcutEvent] = []
    private(set) var failures: [ShortcutError] = []
    private(set) var captured: [CaptureInput] = []

    func recordCapture(_ input: CaptureInput) {
        captured.append(input)
    }

    func record(_ event: ShortcutEvent) {
        events.append(event)
    }

    func recordFailure(_ error: ShortcutError) {
        failures.append(error)
    }
}

/// Suspends callers of `wait()` until `open()` is called.
@MainActor
final class Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !isOpen else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        for waiter in waiters { waiter.resume() }
        waiters = []
    }
}

/// Yields the main actor until `condition` holds or the attempt budget runs out.
@MainActor
func yieldUntil(_ condition: () -> Bool) async {
    for _ in 0..<1_000 where !condition() {
        await Task.yield()
    }
}
