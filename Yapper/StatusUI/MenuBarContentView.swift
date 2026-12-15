import AppKit
import SwiftUI

/// Renders dictation status, permissions, and model readiness. Sends intents only; owns no audio,
/// speech, or permission logic. Every permission prompt and download starts from a button here.
/// Sections with nothing to say are not rendered, and neither are the dividers around them.
struct MenuBarContentView: View {
    let app: AppComposition

    @State private var permissionsExpanded = false

    /// Vertical spacing between items within the menu's sections.
    private static let sectionSpacing: CGFloat = 8
    /// Extra room under a segmented picker, before the next Divider.
    private static let pickerBottomSpacing: CGFloat = 6

    private var permissionStatuses: [(StatusPresentation.Permission, PermissionStatus?)] {
        [
            (.inputMonitoring, app.inputMonitoringPermission),
            (.microphone, app.microphonePermission),
            (.accessibility, app.accessibilityPermission),
        ]
    }

    private var attentionCount: Int {
        StatusPresentation.attentionCount(permissionStatuses.map(\.1))
    }

    private var modelReadiness: String? {
        StatusPresentation.readiness(app.transcriptionReadiness, locale: app.coordinator.locale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.sectionSpacing) {
            dictationSection
            Divider()
            modeSection
            Divider()
            outputSection
            Divider()
            permissionsSection
            if modelReadiness != nil || app.modelInstall != .idle {
                Divider()
                modelSection
            }
            Divider()
            Button("Quit Yapper") {
                Task {
                    await app.stop()
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .font(.callout)
        .padding(12)
        .frame(width: 300, alignment: .leading)
        .task { await app.refreshStatus() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await app.refreshStatus() }
        }
    }

    @ViewBuilder private var dictationSection: some View {
        Text(StatusPresentation.title(for: app.coordinator.state))
            .font(.headline)
            .fixedSize(horizontal: false, vertical: true)
        PushToTalkShortcutRow(app: app)
        if let error = app.shortcutError {
            Text(StatusPresentation.message(for: error))
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
        if app.coordinator.state.isActive {
            Button("Cancel Dictation") { Task { await app.cancelDictation() } }
        }
    }

    /// Default / AI / Notes. Applies from the next dictation on.
    private var modeSection: some View {
        VStack(alignment: .leading, spacing: Self.sectionSpacing) {
            Text("Mode").font(.subheadline.weight(.semibold))
            SegmentedChoice(
                label: "Mode",
                options: Array(TranscriptMode.allCases),
                selection: Binding(get: { app.transcriptMode }, set: { app.selectTranscriptMode($0) }),
                title: \.title,
                help: { StatusPresentation.summary(for: $0) }
            )
            if app.transcriptMode != .standard,
                let note = StatusPresentation.formattingNote(app.formattingAvailability)
            {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, Self.pickerBottomSpacing)
    }

    /// Text / Audio / Text + Audio. Applies from the next dictation on.
    private var outputSection: some View {
        VStack(alignment: .leading, spacing: Self.sectionSpacing) {
            Text("Output").font(.subheadline.weight(.semibold))
            SegmentedChoice(
                label: "Output",
                options: Array(OutputMode.allCases),
                selection: Binding(get: { app.outputMode }, set: { app.selectOutputMode($0) }),
                title: \.title,
                help: { StatusPresentation.summary(for: $0) }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, Self.pickerBottomSpacing)
    }

    /// One collapsible row: a compact summary on the parent, the three permissions inside.
    private var permissionsSection: some View {
        DisclosureGroup(isExpanded: $permissionsExpanded) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(permissionStatuses, id: \.0) { permission, status in
                    permissionRow(permission, status: status)
                }
            }
            .padding(.top, 4)
        } label: {
            HStack {
                Text("Permissions").font(.subheadline.weight(.semibold))
                Spacer()
                permissionsSummary
            }
        }
        .onAppear {
            permissionsExpanded = StatusPresentation.defaultExpanded(attentionCount: attentionCount)
        }
        .onChange(of: attentionCount) { previous, current in
            if StatusPresentation.shouldExpand(from: previous, to: current) { permissionsExpanded = true }
        }
    }

    @ViewBuilder private var permissionsSummary: some View {
        if attentionCount > 0 {
            Label(StatusPresentation.attentionSummary(count: attentionCount), systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        } else if StatusPresentation.allAllowed(permissionStatuses.map(\.1)) {
            Image(systemName: "checkmark.circle").foregroundStyle(.green)
        }
    }

    private func permissionRow(_ permission: StatusPresentation.Permission, status: PermissionStatus?) -> some View {
        let prompt = StatusPresentation.prompt(for: permission, status: status)
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                if status == .authorized {
                    Image(systemName: "checkmark.circle").foregroundStyle(.green)
                } else if StatusPresentation.needsAttention(status) {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                }
                Text(StatusPresentation.title(for: permission))
                Spacer()
                if case .button(let title) = prompt {
                    Button(title) { request(permission) }
                }
            }
            if case .caption(let text) = prompt {
                caption(text)
            }
            if permission == .accessibility, let note = shortcutKeysNote {
                caption(note)
            }
        }
    }

    private var shortcutKeysNote: String? {
        StatusPresentation.shortcutKeysNote(
            accessibility: app.accessibilityPermission, isPushToTalkActive: app.isPushToTalkActive,
            consumesShortcutKeys: app.consumesShortcutKeys, shortcut: app.pushToTalkShortcut)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func request(_ permission: StatusPresentation.Permission) {
        switch permission {
        case .inputMonitoring: app.requestInputMonitoringAccess()
        case .microphone: Task { await app.requestMicrophoneAccess() }
        case .accessibility: app.requestAccessibilityAccess()
        }
    }

    /// Only when a download is needed, in progress, or failed; the two-step, user-confirmed download.
    @ViewBuilder private var modelSection: some View {
        if let readiness = modelReadiness {
            Text(readiness)
                .fixedSize(horizontal: false, vertical: true)
        }
        switch app.modelInstall {
        case .awaitingConfirmation:
            Text(StatusPresentation.downloadConsent)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Download") { Task { await app.confirmModelDownload() } }
                    .keyboardShortcut(.defaultAction)
                Button("Not Now") { app.declineModelDownload() }
            }
        case .installing:
            ProgressView("Downloading speech model…")
        case .idle, .failed:
            if case .failed(let error) = app.modelInstall {
                Text(StatusPresentation.message(for: .transcription(error)))
                    .foregroundStyle(.red)
            }
            if app.transcriptionReadiness == .modelNotInstalled {
                Button("Download Speech Model…") { app.requestModelDownload() }
            }
        }
    }
}
