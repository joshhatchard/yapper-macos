import Foundation

/// User-facing text and symbols for app state. Pure, so the menu content stays declarative.
/// Every string is a single short sentence.
enum StatusPresentation {
    static func title(for state: DictationState) -> String {
        switch state {
        case .idle: "Ready"
        case .recording: "Recording…"
        case .transcribing: "Transcribing…"
        case .formatting: "Formatting…"
        case .completed: "Inserted"
        case .completedUnformatted: "Inserted without formatting"
        case .completedTextOnly: "Inserted text only; audio export failed"
        case .cancelled: "Cancelled"
        case .failed(let failure): message(for: failure)
        }
    }

    /// What the menu bar item draws. The mark comes from the asset catalog; errors stay an SF Symbol so they
    /// look different from every normal state.
    enum StatusIcon: Equatable {
        /// An image set name in Assets.xcassets.
        case asset(String)
        /// An SF Symbol name.
        case symbol(String)

        /// Grey template mark that adapts to a light or dark menu bar.
        static let idle = StatusIcon.asset("MenuBarIdle")
        /// Mark with the accent-blue cursor, with a light and a dark rendering in the catalog.
        static let active = StatusIcon.asset("MenuBarListening")
        static let failed = StatusIcon.symbol("exclamationmark.triangle")
    }

    /// Idle and finished states show the quiet mark; recording and the work that follows it (transcribing,
    /// formatting) show the accent cursor; a failure shows the warning triangle.
    static func icon(for state: DictationState) -> StatusIcon {
        switch state {
        case .idle, .completed, .completedUnformatted, .completedTextOnly, .cancelled: .idle
        case .recording, .transcribing, .formatting: .active
        case .failed: .failed
        }
    }

    static func message(for failure: DictationFailure) -> String {
        switch failure {
        case .audioCapture(let error): message(for: error)
        case .transcription(let error): message(for: error)
        case .textInsertion(let error): message(for: error)
        case .emptyTranscript: "No speech recognized."
        case .noInsertionTarget: "Focus a text field in another app first."
        }
    }

    /// A model status worth showing; nil when ready or still being checked.
    static func readiness(_ availability: TranscriptionAvailability?, locale: Locale) -> String? {
        let language = locale.localizedString(forIdentifier: locale.identifier) ?? locale.identifier
        return switch availability {
        case nil, .ready: nil
        case .modelNotInstalled: "The \(language) speech model needs a one-time download."
        case .unsupportedLocale: "\(language) isn't supported for on-device dictation."
        case .unavailable: "On-device dictation is unavailable on this Mac."
        }
    }

    static let downloadConsent = "Apple provides this one-time download; your audio stays on this Mac."

    /// Tooltip for the Mode picker.
    static func summary(for mode: TranscriptMode) -> String {
        switch mode {
        case .standard: "Inserts exactly what you said."
        case .ai: "Turns what you said into a clear AI prompt."
        case .notes: "Turns what you said into short bullet notes."
        }
    }

    /// Tooltip for the Output picker.
    static func summary(for mode: OutputMode) -> String {
        switch mode {
        case .text: "Types what you said."
        case .audio: "Pastes your recording as an audio file."
        case .textAndAudio: "Pastes the audio file, then types what you said."
        }
    }

    /// Why AI and Notes modes cannot format right now; nil when they can (or it is still being checked).
    static func formattingNote(_ availability: FormattingAvailability?) -> String? {
        switch availability {
        case nil, .ready: nil
        case .appleIntelligenceNotEnabled: "Turn on Apple Intelligence in System Settings to use this mode."
        case .deviceNotEligible: "This mode needs Apple Intelligence, which this Mac doesn't support."
        case .modelNotReady: "Apple Intelligence is still downloading its model."
        case .unavailable: "On-device formatting is unavailable right now."
        }
    }

    enum Permission: Equatable {
        case inputMonitoring, microphone, accessibility
    }

    static func title(for permission: Permission) -> String {
        switch permission {
        case .inputMonitoring: "Input Monitoring"
        case .microphone: "Microphone"
        case .accessibility: "Accessibility"
        }
    }

    /// A status that needs action; granted or still-being-checked (nil) does not.
    static func needsAttention(_ status: PermissionStatus?) -> Bool {
        status != nil && status != .authorized
    }

    static func attentionCount(_ statuses: [PermissionStatus?]) -> Int {
        statuses.filter(needsAttention).count
    }

    static func allAllowed(_ statuses: [PermissionStatus?]) -> Bool {
        statuses.allSatisfy { $0 == .authorized }
    }

    static func attentionSummary(count: Int) -> String {
        count == 1 ? "1 needs attention" : "\(count) need attention"
    }

    /// Expanded when anything needs action.
    static func defaultExpanded(attentionCount: Int) -> Bool {
        attentionCount > 0
    }

    /// Re-expand when another permission starts needing action.
    static func shouldExpand(from previous: Int, to current: Int) -> Bool {
        current > previous
    }

    /// The one thing a permission row offers when it needs action.
    enum PermissionPrompt: Equatable {
        case button(String)
        /// Only System Settings can fix it.
        case caption(String)
    }

    /// nil when the permission is granted or still being checked.
    static func prompt(for permission: Permission, status: PermissionStatus?) -> PermissionPrompt? {
        guard needsAttention(status) else { return nil }
        switch permission {
        case .inputMonitoring, .microphone:
            return status == .notDetermined ? .button("Allow…") : .caption("Off. Enable it in System Settings.")
        case .accessibility:
            // macOS has no "not asked yet" state for Accessibility, so the button always applies.
            return .button("Allow…")
        }
    }

    /// Shown in the Accessibility row while push-to-talk runs listen-only and the shortcut has an ordinary
    /// key that therefore also reaches other apps (fn + N would still open Notification Center). nil when
    /// keys are swallowed, the shortcut is modifiers only, push-to-talk is off, or Accessibility is unknown.
    static func shortcutKeysNote(
        accessibility: PermissionStatus?, isPushToTalkActive: Bool, consumesShortcutKeys: Bool,
        shortcut: PushToTalkShortcut
    ) -> String? {
        guard let accessibility, isPushToTalkActive, !consumesShortcutKeys, !shortcut.keys.isEmpty else { return nil }
        return accessibility == .authorized
            ? "Your shortcut's keys also reach other apps."
            : "Without it, your shortcut's keys also reach other apps."
    }

    static func message(for error: ShortcutError) -> String {
        switch error {
        case .permissionDenied: "Allow Input Monitoring to use push-to-talk."
        case .eventTapUnavailable: "Couldn't watch the shortcut keys. Check Input Monitoring, then reopen Yapper."
        case .eventTapDisabled: "The push-to-talk listener stopped. Reopen this menu to retry."
        }
    }

    private static func message(for error: AudioCaptureError) -> String {
        switch error {
        case .permissionDenied: "Microphone access is off."
        case .noInputDevice: "No microphone found."
        case .alreadyCapturing, .notCapturing: "Recording got out of sync. Try again."
        case .engineFailed: "Couldn't start the microphone."
        case .storageFailed: "Couldn't save the recording."
        }
    }

    private static func message(for error: TranscriptionError) -> String {
        switch error {
        case .unsupportedLocale: "This language isn't supported on-device."
        case .modelUnavailable: "The speech model isn't installed."
        case .permissionDenied: "Speech recognition access is off."
        case .recognitionFailed: "Transcription failed."
        case .cancelled: "Transcription cancelled."
        }
    }

    private static func message(for error: TextInsertionError) -> String {
        switch error {
        case .accessibilityPermissionDenied: "Accessibility access is off."
        case .targetNoLongerFocused: "You switched apps, so nothing was inserted."
        case .targetTerminated: "The target app quit."
        case .noFocusedElement: "No text field is focused."
        case .unsupportedFocusedElement: "That control isn't a text field."
        case .insertionFailed: "The app rejected the text."
        case .secureInputActive: "A password field is active, so nothing was pasted."
        }
    }
}
