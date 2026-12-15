/// What a finished dictation delivers to the focused app. Chosen in Settings, stored in preferences.
enum OutputMode: String, CaseIterable, Codable, Sendable {
    /// The transcript only.
    case text
    /// The recorded audio as an `.m4a` file, pasted like an attachment.
    case audio
    /// The audio file first, then the transcript as a second paste.
    case textAndAudio

    var title: String {
        switch self {
        case .text: "Text"
        case .audio: "Audio"
        case .textAndAudio: "Text + Audio"
        }
    }

    var includesText: Bool { self != .audio }
    var includesAudio: Bool { self != .text }
}
