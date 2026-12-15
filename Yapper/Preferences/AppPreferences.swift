import Foundation

/// User settings only. Never contains audio or transcripts. Data saved by older builds with the Carbon-era
/// `shortcut` key still decodes; that key is ignored (the push-to-talk keys live in `pushToTalkShortcut`, whose
/// older modifier-only form migrates in `PushToTalkShortcut`'s decoder).
struct AppPreferences: Equatable, Sendable, Codable {
    var localeIdentifier: String
    var transcriptMode: TranscriptMode = .standard
    var outputMode: OutputMode = .text
    var pushToTalkShortcut: PushToTalkShortcut = .default

    private enum CodingKeys: String, CodingKey {
        case localeIdentifier
        case transcriptMode
        case outputMode
        case pushToTalkShortcut
    }
}

extension AppPreferences {
    static func defaults(locale: Locale) -> AppPreferences {
        AppPreferences(localeIdentifier: locale.identifier)
    }

    /// A missing or unreadable mode or shortcut (older builds, hand edits) decodes as its default
    /// (`.standard` transcript, `.text` output, fn + Shift) instead of failing, so the stored locale is never lost.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        localeIdentifier = try container.decode(String.self, forKey: .localeIdentifier)
        let mode = try? container.decodeIfPresent(String.self, forKey: .transcriptMode)
        transcriptMode = mode.flatMap(TranscriptMode.init(rawValue:)) ?? .standard
        let output = try? container.decodeIfPresent(String.self, forKey: .outputMode)
        outputMode = output.flatMap(OutputMode.init(rawValue:)) ?? .text
        let shortcut = try? container.decodeIfPresent(PushToTalkShortcut.self, forKey: .pushToTalkShortcut)
        pushToTalkShortcut = shortcut ?? .default
    }
}
