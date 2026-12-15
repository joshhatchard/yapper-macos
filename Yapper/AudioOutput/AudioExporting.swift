import Foundation

/// Turns a finished recording into a shareable `.m4a` file, and tidies up old exports.
protocol AudioExporting: Sendable {
    /// Writes an AAC `.m4a` copy of `audio` to a new file and returns its URL. `audio` is left untouched,
    /// so the caller still owns and discards the original recording.
    func export(_ audio: CapturedAudio) async throws(AudioExportError) -> URL
    /// Deletes exported files that have outlived the exporter's retention period.
    func removeExpiredExports()
}

/// Why a recording could not be exported as `.m4a`.
enum AudioExportError: Error, Equatable, Sendable {
    case exportFailed(String)
}
