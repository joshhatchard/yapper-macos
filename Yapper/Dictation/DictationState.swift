/// Observable lifecycle of a single dictation session.
enum DictationState: Equatable, Sendable {
    case idle
    case recording
    case transcribing
    /// AI or Notes mode: the on-device model is rewriting the transcript.
    case formatting
    case completed
    /// Inserted the raw transcript because formatting was unavailable or failed.
    case completedUnformatted(FormattingError)
    /// Audio output was requested but the recording could not be exported, so only the transcript was inserted.
    case completedTextOnly(AudioExportError)
    case failed(DictationFailure)
    case cancelled
}

extension DictationState {
    /// True while a session owns the microphone or is processing its audio.
    var isActive: Bool {
        switch self {
        case .recording, .transcribing, .formatting:
            true
        case .idle, .completed, .completedUnformatted, .completedTextOnly, .failed, .cancelled:
            false
        }
    }
}
