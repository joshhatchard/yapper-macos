import AVFoundation
import Foundation
import Testing

@testable import Yapper

@Suite("AACAudioExporter")
struct AACAudioExporterTests {
    let scratch = TemporaryDirectory()
    let exports = TemporaryDirectory()

    /// 2026-12-01 14:03:22 in the current time zone, so the expected file name does not depend on where tests run.
    static let moment = Calendar(identifier: .gregorian).date(
        from: DateComponents(year: 2026, month: 12, day: 1, hour: 14, minute: 3, second: 22))!

    func makeExporter(
        retention: Duration = AACAudioExporter.defaultRetention, now: Date = AACAudioExporterTests.moment
    ) -> AACAudioExporter {
        AACAudioExporter(directory: exports.url, retention: retention, now: { now })
    }

    /// A real one-second PCM recording in CAF, like `RecordingFile` writes.
    func makeRecording() throws -> CapturedAudio {
        let format = TestAudio.format(sampleRate: 48_000, channels: 1)
        let file = try RecordingFile(in: scratch.url, format: format)
        file.append(TestAudio.tone(format: format, seconds: 1))
        return try file.finish()
    }

    @Test("a PCM recording is exported as a readable AAC m4a of the same length")
    func exportsAAC() async throws {
        let audio = try makeRecording()

        let url = try await makeExporter().export(audio)

        #expect(url.pathExtension == "m4a")
        let exported = try AVAudioFile(forReading: url)
        #expect(exported.fileFormat.settings[AVFormatIDKey] as? UInt32 == kAudioFormatMPEG4AAC)
        let seconds = Double(exported.length) / exported.processingFormat.sampleRate
        #expect(abs(seconds - 1) < 0.1)
    }

    @Test("the file is named after the time of export in a folder of its own")
    func naming() async throws {
        let url = try await makeExporter().export(try makeRecording())

        #expect(url.lastPathComponent == "Yapper dictation 2026-12-01 14-03-22.m4a")
        #expect(url.deletingLastPathComponent().standardizedFileURL == exports.url.standardizedFileURL)
    }

    @Test("two exports in the same second get distinct names")
    func collisionsGetACounter() async throws {
        let exporter = makeExporter()
        let audio = try makeRecording()

        let first = try await exporter.export(audio)
        let second = try await exporter.export(audio)

        #expect(first != second)
        #expect(second.lastPathComponent == "Yapper dictation 2026-12-01 14-03-22 2.m4a")
    }

    @Test("the original recording is left in place")
    func originalIsUntouched() async throws {
        let audio = try makeRecording()

        _ = try await makeExporter().export(audio)

        #expect(FileManager.default.fileExists(atPath: audio.fileURL.path))
    }

    @Test("a recording that is already m4a is copied, not re-encoded")
    func m4aIsCopied() async throws {
        let encoded = try await makeExporter().export(try makeRecording())
        let source = scratch.url.appending(path: "existing.m4a")
        try FileManager.default.copyItem(at: encoded, to: source)
        let audio = CapturedAudio(fileURL: source, duration: .seconds(1))

        let copy = try await makeExporter(now: Self.moment.addingTimeInterval(60)).export(audio)

        #expect(try Data(contentsOf: copy) == Data(contentsOf: source))
    }

    @Test("an unreadable recording fails the export and leaves no file behind")
    func failureLeavesNothing() async throws {
        let missing = CapturedAudio(fileURL: scratch.url.appending(path: "missing.caf"), duration: .seconds(1))
        let garbage = scratch.url.appending(path: "garbage.caf")
        try Data("not audio".utf8).write(to: garbage)

        for audio in [missing, CapturedAudio(fileURL: garbage, duration: .seconds(1))] {
            await #expect(throws: AudioExportError.self) {
                try await makeExporter().export(audio)
            }
        }
        #expect(exports.fileNames.isEmpty)
    }

    // MARK: Expiry

    func plantExport(named name: String, age: TimeInterval) throws {
        let url = exports.url.appending(path: name)
        try Data("x".utf8).write(to: url)
        try FileManager.default.setAttributes(
            [.modificationDate: Self.moment.addingTimeInterval(-age)], ofItemAtPath: url.path)
    }

    @Test("exports older than the retention period are deleted and newer ones kept")
    func removesOnlyExpired() throws {
        try plantExport(named: "Yapper dictation old.m4a", age: 25 * 3600)
        try plantExport(named: "Yapper dictation fresh.m4a", age: 23 * 3600)

        makeExporter().removeExpiredExports()

        #expect(exports.fileNames == ["Yapper dictation fresh.m4a"])
    }

    @Test("files the exporter did not name are never deleted, however old")
    func leavesOtherFilesAlone() throws {
        try plantExport(named: "notes.m4a", age: 48 * 3600)
        try plantExport(named: "Yapper dictation old.txt", age: 48 * 3600)

        makeExporter().removeExpiredExports()

        #expect(exports.fileNames == ["Yapper dictation old.txt", "notes.m4a"])
    }

    @Test("cleanup with no exports folder is harmless")
    func missingDirectory() {
        let exporter = AACAudioExporter(directory: exports.url.appending(path: "absent"))

        exporter.removeExpiredExports()

        #expect(exports.fileNames.isEmpty)
    }
}
