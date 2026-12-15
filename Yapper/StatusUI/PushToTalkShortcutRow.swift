import SwiftUI

/// The push-to-talk shortcut as keycaps with a Change… button, and the inline recording flow that
/// replaces it while a new shortcut is held. Sends intents only; recording logic lives in
/// `AppComposition` and `ShortcutRecorder`, text in `ShortcutPresentation`.
struct PushToTalkShortcutRow: View {
    let app: AppComposition

    /// Whether this row started the recording in progress, so closing one window (the menu or Settings)
    /// cancels only its own recording and never leaves push-to-talk suspended.
    @State private var startedRecording = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let recorder = app.shortcutRecorder {
                recordingRow(recorder)
            } else {
                currentRow
            }
        }
        .onChange(of: app.shortcutRecorder == nil) { _, ended in
            if ended { startedRecording = false }
        }
        .onDisappear {
            if startedRecording { app.cancelShortcutRecording() }
        }
    }

    private var currentRow: some View {
        Group {
            HStack(spacing: 6) {
                Text(ShortcutPresentation.title)
                Spacer()
                Keycaps(labels: app.pushToTalkShortcut.chord.keycaps)
                    .help(ShortcutPresentation.instruction(for: app.pushToTalkShortcut))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(ShortcutPresentation.instruction(for: app.pushToTalkShortcut))
                Button(ShortcutPresentation.changeTitle) {
                    app.beginShortcutRecording()
                    startedRecording = app.shortcutRecorder != nil
                }
                .controlSize(.small)
                .disabled(!app.canChangeShortcut)
                .help(app.canChangeShortcut ? "" : ShortcutPresentation.changeUnavailableHelp)
            }
            if let warning = ShortcutPresentation.warning(for: app.pushToTalkShortcut) {
                Text(warning)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func recordingRow(_ recorder: ShortcutRecorder) -> some View {
        HStack(spacing: 6) {
            Text(ShortcutPresentation.recordingPrompt)
            Spacer()
            Keycaps(labels: recorder.held.keycaps)
            Button("Cancel") { app.cancelShortcutRecording() }
                .controlSize(.small)
                .keyboardShortcut(.cancelAction)
        }
    }
}

/// Key labels drawn as small rounded keycaps, e.g. [fn] [⇧] [N].
private struct Keycaps: View {
    let labels: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(labels, id: \.self) { label in
                Text(label)
                    .font(.caption.weight(.medium))
                    .frame(minWidth: 14)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
    }
}
