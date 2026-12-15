import Foundation

/// Delivers a finished dictation to the target app according to an `OutputMode`.
///
/// Audio goes first so that in Text + Audio the file lands before the words. If the audio cannot be
/// exported, the transcript is inserted instead so nothing said is lost.
@MainActor
struct OutputDelivery {
    /// What reached the target app.
    enum Outcome: Equatable {
        /// Everything the mode asked for.
        case delivered
        /// The audio could not be exported, so only the transcript was inserted.
        case textOnly(AudioExportError)
    }

    let textInserter: any TextInserting
    let audioExporter: any AudioExporting

    /// Inserts `text` and/or the exported `audio` into `target`. Insertion failures are thrown;
    /// an export failure is not, it degrades to a text insertion and is reported in the outcome.
    func deliver(
        text: String,
        audio: CapturedAudio,
        mode: OutputMode,
        to target: InsertionTarget
    ) async throws(TextInsertionError) -> Outcome {
        var exportFailure: AudioExportError?
        if mode.includesAudio {
            switch await export(audio) {
            case .success(let file): try await textInserter.insert(audioFileAt: file, into: target)
            case .failure(let error): exportFailure = error
            }
        }
        if mode.includesText || exportFailure != nil {
            try await textInserter.insert(text, into: target)
        }
        return exportFailure.map(Outcome.textOnly) ?? .delivered
    }

    private func export(_ audio: CapturedAudio) async -> Result<URL, AudioExportError> {
        do {
            return .success(try await audioExporter.export(audio))
        } catch {
            return .failure(error)
        }
    }
}
