/// Push-to-talk on a configurable key combination, built on an injected key tap and Input Monitoring check.
///
/// The tap is installed only by `start`, and only when Input Monitoring is already authorized; the
/// permission prompt appears only through `requestPermission()`. Every press is paired with a release,
/// including when the tap is stopped, replaced, or disabled by macOS while held, when the shortcut changes
/// while held, and when a capture begins while held. While capturing, no press is ever emitted.
///
/// Key state lives only in memory: the keys down right now (forgotten as they go up) and the keys whose
/// events are being swallowed. Every event is compared with the shortcut (or handed to a recording), then
/// dropped; nothing is stored or logged. Only the shortcut's own keys are ever swallowed, outside a recording.
@MainActor
final class PushToTalkMonitor: ShortcutMonitoring {
    private let tap: any KeyEventTapping
    private let authorization: any InputMonitoringAuthorizing
    private var gesture = PushToTalkGesture(shortcut: .default)
    private var held = KeyChord.none
    private var consumption = KeyConsumption()
    private var onEvent: (@MainActor (ShortcutEvent) -> Void)?
    private var onFailure: (@MainActor (ShortcutError) -> Void)?
    /// Set while recording a new shortcut; key changes go here instead of to the gesture.
    private var onCapture: (@MainActor (CaptureInput) -> Void)?
    /// Identifies the live tap; events tagged with an older value are stale and dropped.
    private var generation = 0
    private(set) var consumesKeys = false

    init(tap: any KeyEventTapping, authorization: any InputMonitoringAuthorizing) {
        self.tap = tap
        self.authorization = authorization
    }

    var isRunning: Bool { onEvent != nil }

    func permissionStatus() -> PermissionStatus {
        authorization.status()
    }

    func requestPermission() -> PermissionStatus {
        authorization.request()
        return authorization.status()
    }

    func start(
        consumingKeys: Bool,
        onEvent: @escaping @MainActor (ShortcutEvent) -> Void,
        onFailure: @escaping @MainActor (ShortcutError) -> Void
    ) throws(ShortcutError) {
        stop()
        guard authorization.status() == .authorized else { throw .permissionDenied }
        let current = generation
        let handler: @MainActor (KeyTapEvent) -> KeyDisposition = { [weak self] event in
            self?.receive(event, generation: current) ?? .pass
        }
        consumesKeys = consumingKeys && startFiltering(handler)
        if !consumesKeys {
            try tap.start(mode: .listenOnly, onEvent: handler)
        }
        self.onEvent = onEvent
        self.onFailure = onFailure
    }

    func stop() {
        guard let onEvent else { return }
        generation += 1
        self.onEvent = nil
        onFailure = nil
        onCapture = nil
        consumesKeys = false
        tap.stop()
        held = .none
        consumption = KeyConsumption()
        if let edge = gesture.reset() { onEvent(edge) }
    }

    func setShortcut(_ shortcut: PushToTalkShortcut) {
        if let edge = gesture.change(to: shortcut) { onEvent?(edge) }
    }

    func beginCapture(onInput: @escaping @MainActor (CaptureInput) -> Void) -> Bool {
        guard let onEvent else { return false }
        if let edge = gesture.reset() { onEvent(edge) }
        onCapture = onInput
        return true
    }

    func endCapture() {
        onCapture = nil
    }

    /// A refused filtering tap (no Accessibility) is not an error: the caller falls back to listen-only.
    private func startFiltering(_ handler: @escaping @MainActor (KeyTapEvent) -> KeyDisposition) -> Bool {
        do {
            try tap.start(mode: .filtering, onEvent: handler)
            return true
        } catch {
            return false
        }
    }

    private func receive(_ event: KeyTapEvent, generation: Int) -> KeyDisposition {
        guard generation == self.generation, onEvent != nil else { return .pass }
        switch event {
        case .key(let input):
            return handle(input)
        case .disabled:
            recoverFromDisabledTap()
            return .pass
        }
    }

    private func handle(_ input: KeyInput) -> KeyDisposition {
        held.apply(input)
        let claim: KeyClaim
        if let onCapture {
            claim = .all
            if input == .keyDown(.escape) {
                onCapture(.escape)
            } else if !input.isRepeat {
                onCapture(.held(held))
            }
        } else {
            if let edge = gesture.update(held) { onEvent?(edge) }
            claim = gesture.isHeld ? .keys(gesture.shortcut.keys) : .none
        }
        return consumption.disposition(for: input, claim: claim)
    }

    /// Changes made while the tap was off were missed, so resync from the current keyboard state. Only keys
    /// already known to be down (or swallowed) are queried.
    private func recoverFromDisabledTap() {
        guard tap.reenable() else {
            let onFailure = onFailure
            stop()
            onFailure?(.eventTapDisabled)
            return
        }
        held = tap.currentKeys(among: held.keys.union(consumption.swallowed))
        consumption.forgetReleased(stillDown: held.keys)
        if let onCapture {
            onCapture(.held(held))
        } else if let edge = gesture.update(held) {
            onEvent?(edge)
        }
    }
}
