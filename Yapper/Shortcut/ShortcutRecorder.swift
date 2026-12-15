/// What the monitor hands a shortcut recording.
enum CaptureInput: Equatable, Sendable {
    /// The keys held now, after a key went down or up.
    case held(KeyChord)
    /// Esc went down: cancel. Esc itself is never part of a shortcut.
    case escape
}

/// Records a new push-to-talk shortcut from live key state. Pure state machine; one value per recording,
/// so a recording that is not in progress is simply no `ShortcutRecorder`.
///
/// The user holds any keys and lets go: the full set held at the moment the first key goes up (the peak
/// set) is committed, however many keys it has. Esc cancels. A release that leaves nothing recorded (a key
/// that was already down when recording began) is ignored and recording carries on.
struct ShortcutRecorder: Equatable, Sendable {
    enum Outcome: Equatable, Sendable {
        case commit(PushToTalkShortcut)
        case cancel
    }

    /// The keys down right now, for live feedback.
    private(set) var held = KeyChord.none

    /// Feeds the next input. Returns how the recording ends, or nil while still listening.
    mutating func handle(_ input: CaptureInput) -> Outcome? {
        switch input {
        case .escape:
            return .cancel
        case .held(let now):
            let peak = held
            held = now
            guard !peak.isSubset(of: now) else { return nil }
            return PushToTalkShortcut(peak).map(Outcome.commit)
        }
    }
}
