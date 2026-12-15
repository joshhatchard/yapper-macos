import AVFoundation
import Foundation

/// Exports recordings as AAC `.m4a` files in a per-user temporary folder.
///
/// The `.m4a` is what Notion, iMessage and Slack accept as audio; the capture format (PCM in CAF) is
/// not. A recording that is already `.m4a` is copied as-is. Exports must outlive the paste because the
/// target app may read the file after Cmd-V returns, so they are not deleted per dictation; instead
/// `removeExpiredExports()` deletes those older than `retention`. Only files this type names are touched.
struct AACAudioExporter: AudioExporting {
    /// Exports are kept this long before `removeExpiredExports()` deletes them.
    static let defaultRetention: Duration = .seconds(24 * 60 * 60)
    static let defaultDirectory = FileManager.default.temporaryDirectory
        .appending(path: "Yapper-Audio", directoryHint: .isDirectory)

    static let namePrefix = "Yapper dictation "
    static let fileExtension = "m4a"

    private static let readChunkFrames: AVAudioFrameCount = 32_768

    private let directory: URL
    private let retention: Duration
    private let now: @Sendable () -> Date

    init(
        directory: URL = AACAudioExporter.defaultDirectory,
        retention: Duration = AACAudioExporter.defaultRetention,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.directory = directory
        self.retention = retention
        self.now = now
    }

    /// Encodes off the calling actor. The file is named `Yapper dictation <date> <time>.m4a`, with a
    /// counter appended if that name is taken. A failed export leaves no partial file behind.
    func export(_ audio: CapturedAudio) async throws(AudioExportError) -> URL {
        let task = Task.detached(priority: .userInitiated) { () -> Result<URL, AudioExportError> in
            do throws(AudioExportError) {
                return .success(try self.exportSynchronously(audio))
            } catch {
                return .failure(error)
            }
        }
        return try await task.value.get()
    }

    func removeExpiredExports() {
        let cutoff = now().addingTimeInterval(-retention.timeInterval)
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files where isExport(file) {
            let modified = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let modified, modified < cutoff { try? FileManager.default.removeItem(at: file) }
        }
    }

    private func isExport(_ file: URL) -> Bool {
        file.lastPathComponent.hasPrefix(Self.namePrefix) && file.pathExtension == Self.fileExtension
    }

    private func exportSynchronously(_ audio: CapturedAudio) throws(AudioExportError) -> URL {
        let destination: URL
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            destination = availableURL()
            if audio.fileURL.pathExtension.lowercased() == Self.fileExtension {
                try FileManager.default.copyItem(at: audio.fileURL, to: destination)
            } else {
                try Self.encode(audio.fileURL, to: destination)
            }
        } catch {
            throw .exportFailed(String(describing: error))
        }
        return destination
    }

    private func availableURL() -> URL {
        let calendar = Calendar(identifier: .gregorian)
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now())
        let date = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        let time = String(format: "%02d-%02d-%02d", parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
        let base = "\(Self.namePrefix)\(date) \(time)"
        var candidate = directory.appending(path: "\(base).\(Self.fileExtension)")
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = directory.appending(path: "\(base) \(counter).\(Self.fileExtension)")
            counter += 1
        }
        return candidate
    }

    /// Reads `source` in chunks and writes it as AAC. Removes the partial file if anything fails.
    private static func encode(_ source: URL, to destination: URL) throws {
        do {
            let input = try AVAudioFile(forReading: source)
            let format = input.processingFormat
            let output = try AVAudioFile(
                forWriting: destination,
                settings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: format.sampleRate,
                    AVNumberOfChannelsKey: format.channelCount,
                ],
                commonFormat: format.commonFormat,
                interleaved: format.isInterleaved
            )
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: readChunkFrames) else {
                throw CocoaError(.fileWriteOutOfSpace)
            }
            while input.framePosition < input.length {
                try input.read(into: buffer)
                try output.write(from: buffer)
            }
            output.close()
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }
}

extension Duration {
    fileprivate var timeInterval: TimeInterval {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
