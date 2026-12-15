import Testing

@testable import Yapper

@MainActor
@Suite("PushToTalkMonitor")
struct PushToTalkMonitorTests {
    let tap = FakeKeyTap()
    let authorization = FakeInputMonitoringAuthorization()
    let recorder = ShortcutEventRecorder()
    let monitor: PushToTalkMonitor

    static let controlOption = PushToTalkShortcut(modifiers: [.control, .option])!
    static let fnN = PushToTalkShortcut(modifiers: [.function], keys: [.n])!
    static let f5 = PushToTalkShortcut(keys: [.f5])!

    init() {
        monitor = PushToTalkMonitor(tap: tap, authorization: authorization)
    }

    func start(consumingKeys: Bool = true) throws {
        try monitor.start(consumingKeys: consumingKeys, onEvent: recorder.record, onFailure: recorder.recordFailure)
    }

    // MARK: Permission

    @Test(
        "without Input Monitoring permission the tap is never installed and nothing is requested",
        arguments: [PermissionStatus.notDetermined, .denied, .restricted])
    func startRequiresPermission(status: PermissionStatus) {
        authorization.current = status

        #expect(throws: ShortcutError.permissionDenied) { try start() }
        #expect(tap.startAttempts == 0)
        #expect(!monitor.isRunning)
        #expect(authorization.requestCount == 0)
    }

    @Test("status checks never prompt")
    func statusDoesNotPrompt() {
        authorization.current = .notDetermined

        #expect(monitor.permissionStatus() == .notDetermined)
        #expect(authorization.requestCount == 0)
    }

    @Test("requesting permission asks the system once and does not install the tap")
    func requestPermission() {
        authorization.current = .notDetermined
        authorization.afterRequest = .authorized

        #expect(monitor.requestPermission() == .authorized)
        #expect(authorization.requestCount == 1)
        #expect(tap.startAttempts == 0)
    }

    // MARK: Tap mode

    @Test("consuming keys installs a filtering tap")
    func filteringTap() throws {
        try start(consumingKeys: true)

        #expect(tap.mode == .filtering)
        #expect(monitor.consumesKeys)
    }

    @Test("without consuming keys (no Accessibility) the tap only listens")
    func listenOnlyTap() throws {
        try start(consumingKeys: false)

        #expect(tap.startedModes == [.listenOnly])
        #expect(!monitor.consumesKeys)
    }

    @Test("a filtering tap macOS refuses falls back to listen-only")
    func filteringRefusedFallsBack() throws {
        tap.refusesFiltering = true

        try start(consumingKeys: true)

        #expect(tap.startAttempts == 2)
        #expect(tap.startedModes == [.listenOnly])
        #expect(monitor.isRunning)
        #expect(!monitor.consumesKeys)
    }

    // MARK: Events

    @Test("with permission, holding fn + Shift presses and letting go releases")
    func forwardsGesture() throws {
        try start()

        tap.hold([.function])
        tap.hold([.function, .shift])
        tap.hold([.shift])

        #expect(monitor.isRunning)
        #expect(recorder.events == [.pressed, .released])
    }

    @Test("Shift first, then fn, with Command pressed and released while held, still presses once")
    func otherModifiersDoNotDuplicate() throws {
        try start()

        tap.hold([.shift])
        tap.hold([.function, .shift])
        tap.hold([.function, .shift, .command])
        tap.hold([.function, .shift])
        tap.hold([.function])
        tap.hold([])

        #expect(recorder.events == [.pressed, .released])
    }

    // MARK: Swallowing the shortcut's keys

    @Test("fn + N swallows N's down, repeats and up, so the system never sees fn + N")
    func fnNIsSwallowed() throws {
        monitor.setShortcut(Self.fnN)
        try start()

        #expect(tap.hold([.function]) == .pass)
        #expect(tap.press(.n) == .consume)
        #expect(tap.repeatKey(.n) == .consume)
        #expect(tap.release(.n) == .consume)
        #expect(tap.hold([]) == .pass)
        #expect(recorder.events == [.pressed, .released])
    }

    @Test("other keys typed while fn + N is held pass through")
    func otherKeysPassWhileHeld() throws {
        monitor.setShortcut(Self.fnN)
        try start()
        tap.hold([.function])
        tap.press(.n)

        #expect(tap.press(.j) == .pass)
        #expect(tap.release(.j) == .pass)
        #expect(recorder.events == [.pressed])
    }

    @Test("N without fn, or with fn and Shift, is not the shortcut and passes")
    func nonMatchingNPasses() throws {
        monitor.setShortcut(Self.fnN)
        try start()

        #expect(tap.press(.n) == .pass)
        #expect(tap.release(.n) == .pass)
        tap.hold([.function, .shift])
        #expect(tap.press(.n) == .pass)
        #expect(tap.release(.n) == .pass)
        #expect(recorder.events.isEmpty)
    }

    @Test("a single key shortcut presses, swallows itself, and releases")
    func singleKey() throws {
        monitor.setShortcut(Self.f5)
        try start()

        #expect(tap.press(.f5) == .consume)
        #expect(tap.release(.f5) == .consume)
        #expect(recorder.events == [.pressed, .released])
    }

    @Test("a modifier-only shortcut never swallows anything")
    func modifierOnlyPasses() throws {
        try start()

        #expect(tap.hold([.function, .shift]) == .pass)
        #expect(tap.press(.leftArrow) == .pass)
        #expect(tap.release(.leftArrow) == .pass)
        #expect(recorder.events == [.pressed])
    }

    @Test("releasing fn first still swallows N's later repeats and key-up")
    func releaseModifierFirst() throws {
        monitor.setShortcut(Self.fnN)
        try start()
        tap.hold([.function])
        tap.press(.n)

        tap.hold([])

        #expect(tap.repeatKey(.n) == .consume)
        #expect(tap.release(.n) == .consume)
        #expect(recorder.events == [.pressed, .released])
    }

    // MARK: Changing the shortcut

    @Test("after a change only the new shortcut presses")
    func changedShortcutMatches() throws {
        try start()
        monitor.setShortcut(Self.controlOption)

        tap.hold([.function, .shift])
        tap.hold([])
        tap.hold([.control, .option])
        tap.hold([.option])

        #expect(recorder.events == [.pressed, .released])
    }

    @Test("a change set before start applies once running")
    func changeBeforeStart() throws {
        monitor.setShortcut(Self.controlOption)
        try start()

        tap.hold([.control, .option])

        #expect(recorder.events == [.pressed])
    }

    @Test("a change while held releases the old press once, and the old keys never release it again")
    func changeWhileHeldStaysPaired() throws {
        try start()
        tap.hold([.function, .shift])

        monitor.setShortcut(Self.controlOption)
        tap.hold([.function])
        tap.hold([])
        tap.hold([.control, .option])
        tap.hold([])
        monitor.stop()

        #expect(recorder.events == [.pressed, .released, .pressed, .released])
    }

    @Test("a change mid-hold of fn + N releases once and still swallows N's key-up, but not the next N")
    func changeMidHoldKeepsKeystrokePaired() throws {
        monitor.setShortcut(Self.fnN)
        try start()
        tap.hold([.function])
        tap.press(.n)

        monitor.setShortcut(Self.f5)

        #expect(tap.release(.n) == .consume)
        #expect(tap.press(.n) == .pass)
        #expect(tap.release(.n) == .pass)
        #expect(recorder.events == [.pressed, .released])
    }

    @Test("a change while held to a shortcut that is also held does not press until formed again")
    func changeToHeldShortcut() throws {
        try start()
        tap.hold([.function, .shift])

        monitor.setShortcut(PushToTalkShortcut(modifiers: [.function])!)
        tap.hold([.function, .shift, .command])
        tap.hold([.function])

        #expect(recorder.events == [.pressed, .released, .pressed])
    }

    // MARK: Capture (recording a new shortcut)

    @Test("capturing hands held keys to the recorder, swallows them, and never presses")
    func captureSuspendsPushToTalk() throws {
        monitor.setShortcut(Self.fnN)
        try start()

        #expect(monitor.beginCapture(onInput: recorder.recordCapture))
        tap.hold([.function])
        #expect(tap.press(.n) == .consume)
        #expect(tap.repeatKey(.n) == .consume)
        #expect(tap.release(.n) == .consume)

        #expect(
            recorder.captured == [
                .held(KeyChord(modifiers: [.function])), .held(KeyChord(modifiers: [.function], keys: [.n])),
                .held(KeyChord(modifiers: [.function])),
            ])
        #expect(recorder.events.isEmpty)
    }

    @Test("Esc during a capture is reported as cancel, swallowed, and never recorded")
    func captureEscape() throws {
        try start()
        _ = monitor.beginCapture(onInput: recorder.recordCapture)

        #expect(tap.press(.escape) == .consume)

        #expect(recorder.captured == [.escape])
    }

    @Test("keys still down when a capture ends keep their key-ups swallowed")
    func keyUpAfterCaptureEnds() throws {
        try start()
        _ = monitor.beginCapture { _ in }
        tap.press(.k)

        monitor.endCapture()

        #expect(tap.release(.k) == .consume)
    }

    @Test("beginning a capture while held releases the press first")
    func captureWhileHeldReleases() throws {
        try start()
        tap.hold([.function, .shift])

        _ = monitor.beginCapture { _ in }
        tap.hold([])

        #expect(recorder.events == [.pressed, .released])
    }

    @Test("after the capture ends, push-to-talk works again")
    func endCaptureResumes() throws {
        try start()
        _ = monitor.beginCapture { _ in }
        tap.hold([.function, .shift])
        tap.hold([])

        monitor.endCapture()
        tap.hold([.function, .shift])

        #expect(recorder.events == [.pressed])
    }

    @Test("capture is refused while the monitor is not running")
    func captureNeedsRunningMonitor() {
        #expect(!monitor.beginCapture { _ in })
    }

    @Test("stop ends a capture, so a restart goes back to push-to-talk")
    func stopEndsCapture() throws {
        try start()
        _ = monitor.beginCapture(onInput: recorder.recordCapture)

        monitor.stop()
        try start()
        tap.hold([.function, .shift])

        #expect(recorder.captured.isEmpty)
        #expect(recorder.events == [.pressed])
    }

    @Test("a tap re-enabled during capture resyncs the recorder, not the gesture")
    func disabledDuringCapture() throws {
        try start()
        _ = monitor.beginCapture(onInput: recorder.recordCapture)
        tap.current = KeyChord(modifiers: [.function, .shift])

        tap.send(.disabled)

        #expect(recorder.captured == [.held(KeyChord(modifiers: [.function, .shift]))])
        #expect(recorder.events.isEmpty)
    }

    // MARK: Lifecycle

    @Test("stop removes the tap and ignores late events")
    func stopRemovesTap() throws {
        try start()

        monitor.stop()
        tap.hold([.function, .shift])

        #expect(tap.stopCount == 1)
        #expect(!tap.isInstalled)
        #expect(!monitor.isRunning)
        #expect(!monitor.consumesKeys)
        #expect(recorder.events.isEmpty)
    }

    @Test("stop while held emits the missing release once")
    func stopWhileHeldReleases() throws {
        try start()
        tap.hold([.function, .shift])

        monitor.stop()
        tap.hold([])

        #expect(recorder.events == [.pressed, .released])
    }

    @Test("stop without a running tap does nothing")
    func stopWhenIdleIsNoOp() {
        monitor.stop()

        #expect(tap.stopCount == 0)
    }

    @Test("a tap that macOS refuses is reported and leaves nothing running")
    func tapFailurePropagates() {
        tap.startError = .eventTapUnavailable

        #expect(throws: ShortcutError.eventTapUnavailable) { try start() }
        #expect(!monitor.isRunning)
        monitor.stop()
        #expect(tap.stopCount == 0)
    }

    @Test("starting again replaces the tap, releasing a held press and ignoring the old callback")
    func restartReplaces() throws {
        try start()
        tap.hold([.function, .shift])
        let stale = tap.handler

        try start(consumingKeys: false)
        #expect(stale?(.key(.modifiersChanged([]))) == .pass)
        tap.hold([.function, .shift])

        #expect(tap.stopCount == 1)
        #expect(tap.startedModes == [.filtering, .listenOnly])
        #expect(recorder.events == [.pressed, .released, .pressed])
    }

    // MARK: Tap disabled by the system

    @Test("a disabled tap is re-enabled and a hold that is still down stays pressed")
    func disabledWhileStillHeld() throws {
        monitor.setShortcut(Self.fnN)
        try start()
        tap.hold([.function])
        tap.press(.n)

        tap.send(.disabled)

        #expect(tap.reenableCount == 1)
        #expect(tap.queriedKeys == [[.n]])
        #expect(monitor.isRunning)
        #expect(recorder.events == [.pressed])
        #expect(tap.release(.n) == .consume)
    }

    @Test("a key let go while the tap was disabled releases once, and its next keystroke passes whole")
    func disabledMissedRelease() throws {
        monitor.setShortcut(Self.fnN)
        try start()
        tap.hold([.function])
        tap.press(.n)
        tap.current.keys = []  // N went up while the tap was off: no keyUp arrives

        tap.send(.disabled)

        #expect(recorder.events == [.pressed, .released])
        tap.hold([])
        #expect(tap.press(.n) == .pass)
        #expect(tap.release(.n) == .pass)
    }

    @Test("if the tap cannot be re-enabled, the hold is released, the tap removed, and the failure reported")
    func reenableFailure() throws {
        try start()
        tap.hold([.function, .shift])
        tap.reenableSucceeds = false

        tap.send(.disabled)
        tap.hold([.function, .shift])

        #expect(recorder.events == [.pressed, .released])
        #expect(recorder.failures == [.eventTapDisabled])
        #expect(tap.stopCount == 1)
        #expect(!monitor.isRunning)
    }
}
