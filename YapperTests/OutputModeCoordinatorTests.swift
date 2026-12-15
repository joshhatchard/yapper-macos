import Foundation
import Testing

@testable import Yapper

@MainActor
@Suite("DictationCoordinator output modes")
struct OutputModeCoordinatorTests {
    let capture = FakeAudioCapture()
    let transcriber = FakeTranscriber()
    let inserter = FakeTextInserter()
    let formatter = FakeFormatter()
    let exporter = FakeAudioExporter()

    func dictate(output: OutputMode, mode: TranscriptMode = .standard) async -> DictationCoordinator {
        let coordinator = DictationCoordinator(
            audioCapture: capture, transcriber: transcriber, textInserter: inserter, formatter: formatter,
            audioExporter: exporter, locale: Locale(identifier: "en_US"))
        coordinator.outputMode = output
        coordinator.mode = mode
        await coordinator.start()
        await coordinator.finish()
        return coordinator
    }

    @Test("Text inserts the transcript and never exports audio")
    func textMode() async {
        let coordinator = await dictate(output: .text)

        #expect(coordinator.state == .completed)
        #expect(inserter.deliveries == [.text("hello world")])
        #expect(exporter.exported.isEmpty)
    }

    @Test("Audio pastes the exported file and no text")
    func audioMode() async {
        let coordinator = await dictate(output: .audio)

        #expect(coordinator.state == .completed)
        #expect(inserter.deliveries == [.audio(FakeAudioExporter.exportedURL)])
        #expect(exporter.exported == [.sample])
    }

    @Test("Text + Audio pastes the audio first, then the text")
    func textAndAudioMode() async {
        let coordinator = await dictate(output: .textAndAudio)

        #expect(coordinator.state == .completed)
        #expect(inserter.deliveries == [.audio(FakeAudioExporter.exportedURL), .text("hello world")])
    }

    @Test("a failed export falls back to the transcript", arguments: [OutputMode.audio, .textAndAudio])
    func exportFailureFallsBackToText(output: OutputMode) async {
        let failure = AudioExportError.exportFailed("disk full")
        exporter.result = .failure(failure)

        let coordinator = await dictate(output: output)

        #expect(coordinator.state == .completedTextOnly(failure))
        #expect(inserter.deliveries == [.text("hello world")])
    }

    @Test("the original recording is discarded after the export")
    func recordingIsStillDiscarded() async {
        _ = await dictate(output: .audio)

        #expect(capture.discarded == [.sample])
    }

    @Test("an audio paste failure fails the session instead of falling back to text")
    func pasteFailureFails() async {
        inserter.insertError = .secureInputActive

        let coordinator = await dictate(output: .audio)

        #expect(coordinator.state == .failed(.textInsertion(.secureInputActive)))
        #expect(inserter.deliveries.isEmpty)
    }

    @Test("Audio skips formatting; Text + Audio still formats the text")
    func formattingFollowsOutputMode() async {
        _ = await dictate(output: .audio, mode: .notes)
        #expect(formatter.requests.isEmpty)

        _ = await dictate(output: .textAndAudio, mode: .notes)
        #expect(formatter.requests.map(\.mode) == [.notes])
        #expect(inserter.deliveries.last == .text("[notes] hello world"))
    }

    @Test("an output mode change applies from the next session, not the running one")
    func modeChangeAppliesNextSession() async {
        let coordinator = DictationCoordinator(
            audioCapture: capture, transcriber: transcriber, textInserter: inserter, formatter: formatter,
            audioExporter: exporter, locale: Locale(identifier: "en_US"))
        await coordinator.start()
        coordinator.outputMode = .audio
        await coordinator.finish()

        #expect(inserter.deliveries == [.text("hello world")])
    }
}
