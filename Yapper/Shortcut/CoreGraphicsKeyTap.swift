import CoreGraphics

/// `KeyEventTapping` backed by a Core Graphics event tap on `flagsChanged`, `keyDown` and `keyUp`
/// (`KeyTapMapping`).
///
/// The callback reads only the event type, key code, autorepeat bit and modifier flags; it never asks for
/// the characters a key types, and nothing is stored or logged. Each event goes to `onEvent`, which
/// compares it with the configured shortcut. In `.filtering` mode an event is dropped only when `onEvent`
/// says `.consume`; everything else, and everything in `.listenOnly` mode, is returned unchanged. The
/// run-loop source is on the main run loop (common modes), so callbacks arrive on the main thread, also
/// while menus are tracking, and must stay cheap: a filtering tap delays every keystroke until it returns.
@MainActor
final class CoreGraphicsKeyTap: KeyEventTapping {
    private var machPort: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var mode: KeyTapMode?
    private var onEvent: (@MainActor (KeyTapEvent) -> KeyDisposition)?

    var isInstalled: Bool { machPort != nil }

    func start(
        mode: KeyTapMode, onEvent: @escaping @MainActor (KeyTapEvent) -> KeyDisposition
    ) throws(ShortcutError) {
        stop()
        let configuration = KeyTapMapping.configuration(for: mode)
        guard
            let port = CGEvent.tapCreate(
                tap: configuration.location,
                place: configuration.placement,
                options: configuration.options,
                eventsOfInterest: KeyTapMapping.eventsOfInterest,
                callback: keyTapCallback,
                userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { throw .eventTapUnavailable }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            throw .eventTapUnavailable
        }
        machPort = port
        runLoopSource = source
        self.mode = mode
        self.onEvent = onEvent
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func reenable() -> Bool {
        guard let machPort else { return false }
        CGEvent.tapEnable(tap: machPort, enable: true)
        return CGEvent.tapIsEnabled(tap: machPort)
    }

    /// Modifier flags from the session state; ordinary keys from the HID system state, because a key whose
    /// events the filtering tap swallowed never reaches the session state.
    func currentKeys(among keys: Set<KeyCode>) -> KeyChord {
        KeyChord(
            modifiers: ModifierKey.held(in: CGEventSource.flagsState(.combinedSessionState)),
            keys: keys.filter { CGEventSource.keyState(.hidSystemState, key: $0.rawValue) })
    }

    func stop() {
        onEvent = nil
        mode = nil
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
            self.runLoopSource = nil
        }
        if let machPort {
            CGEvent.tapEnable(tap: machPort, enable: false)
            CFMachPortInvalidate(machPort)
            self.machPort = nil
        }
    }

    isolated deinit {
        stop()
    }

    /// True when the event must be dropped.
    fileprivate func deliver(_ event: KeyTapEvent) -> Bool {
        guard let onEvent else { return false }
        return onEvent(event) == .consume && mode == .filtering
    }
}

/// C callback on the main thread (the source is on the main run loop). `userInfo` is the unretained tap,
/// valid until `stop()` invalidates the port. Returns nil only for an event the tap decided to swallow.
private func keyTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo,
        let signal = KeyTapMapping.event(
            type: type,
            keyCode: event.getIntegerValueField(.keyboardEventKeycode),
            isAutorepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
            flags: event.flags)
    else { return Unmanaged.passUnretained(event) }
    let address = UInt(bitPattern: userInfo)
    let swallow = MainActor.assumeIsolated {
        let pointer = UnsafeRawPointer(bitPattern: address)!
        return Unmanaged<CoreGraphicsKeyTap>.fromOpaque(pointer).takeUnretainedValue().deliver(signal)
    }
    return swallow ? nil : Unmanaged.passUnretained(event)
}
