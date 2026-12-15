import Foundation
import Observation

/// Composition root and app-level controller: owns the adapters, wires push-to-talk events into the
/// dictation coordinator, and exposes permission/readiness status plus user intents to StatusUI.
@MainActor
@Observable
final class AppComposition {
    let coordinator: DictationCoordinator
    /// True while the push-to-talk event tap is installed and delivering events.
    private(set) var isPushToTalkActive = false
    /// True while the tap keeps the shortcut's ordinary keys from other apps (needs Accessibility); false
    /// when it only listens.
    private(set) var consumesShortcutKeys = false
    /// The keys that start dictation.
    private(set) var pushToTalkShortcut: PushToTalkShortcut = .default
    /// The recording in progress after `beginShortcutRecording()`; nil when not recording. While it is
    /// non-nil, push-to-talk is suspended.
    private(set) var shortcutRecorder: ShortcutRecorder?
    /// Why push-to-talk could not be turned on or stopped; nil when it is fine or merely awaiting permission.
    private(set) var shortcutError: ShortcutError?
    /// nil until first checked.
    private(set) var inputMonitoringPermission: PermissionStatus?
    private(set) var microphonePermission: PermissionStatus?
    private(set) var accessibilityPermission: PermissionStatus?
    private(set) var transcriptionReadiness: TranscriptionAvailability?
    private(set) var modelInstall: ModelInstallState = .idle
    private(set) var transcriptMode: TranscriptMode = .standard
    private(set) var outputMode: OutputMode = .text
    /// nil until first checked. Needed only by AI and Notes modes.
    private(set) var formattingAvailability: FormattingAvailability?

    @ObservationIgnored private let audioCapture: any AudioCapturing
    @ObservationIgnored private let transcriber: any SpeechTranscribing
    @ObservationIgnored private let textInserter: any TextInserting
    @ObservationIgnored private let formatter: any TranscriptFormatting
    @ObservationIgnored private let audioExporter: any AudioExporting
    @ObservationIgnored private let shortcutMonitor: any ShortcutMonitoring
    @ObservationIgnored private let preferences: any PreferencesStoring
    @ObservationIgnored private let fallbackLocale: Locale
    @ObservationIgnored private var settings: AppPreferences
    @ObservationIgnored private var dispatcher: ShortcutEventDispatcher?
    /// False once `stop()` begins, so queued shortcut events cannot start or finish a session.
    @ObservationIgnored private var acceptsShortcutEvents = false
    /// Whether the running tap was started with Accessibility (asked to consume keys). A change reinstalls
    /// it; a filtering tap macOS refused is not retried until Accessibility changes again.
    @ObservationIgnored private var tapRequestedConsumingKeys = false

    init(
        audioCapture: any AudioCapturing,
        transcriber: any SpeechTranscribing,
        textInserter: any TextInserting,
        formatter: any TranscriptFormatting,
        audioExporter: any AudioExporting,
        shortcutMonitor: any ShortcutMonitoring,
        preferences: any PreferencesStoring,
        fallbackLocale: Locale = .current
    ) {
        self.audioCapture = audioCapture
        self.transcriber = transcriber
        self.textInserter = textInserter
        self.formatter = formatter
        self.audioExporter = audioExporter
        self.shortcutMonitor = shortcutMonitor
        self.preferences = preferences
        self.fallbackLocale = fallbackLocale
        settings = .defaults(locale: fallbackLocale)
        coordinator = DictationCoordinator(
            audioCapture: audioCapture, transcriber: transcriber, textInserter: textInserter, formatter: formatter,
            audioExporter: audioExporter, locale: fallbackLocale)
    }

    /// Loads preferences (or defaults), deletes audio exports older than the retention period, then checks status, which turns on push-to-talk if Input
    /// Monitoring is already granted. Gesture events are serialized into the coordinator: each is
    /// awaited before the next is handled.
    func start() async {
        settings = preferences.load() ?? .defaults(locale: fallbackLocale)
        coordinator.locale = Locale(identifier: settings.localeIdentifier)
        coordinator.mode = settings.transcriptMode
        transcriptMode = settings.transcriptMode
        coordinator.outputMode = settings.outputMode
        outputMode = settings.outputMode
        pushToTalkShortcut = settings.pushToTalkShortcut
        shortcutMonitor.setShortcut(settings.pushToTalkShortcut)
        audioExporter.removeExpiredExports()
        dispatcher = ShortcutEventDispatcher { [weak self] event in await self?.deliver(event) }
        acceptsShortcutEvents = true
        await refreshStatus()
    }

    /// Removes the event tap and cancels any active dictation. A held gesture is abandoned,
    /// not finished, so quitting never inserts text.
    func stop() async {
        acceptsShortcutEvents = false
        shortcutMonitor.stop()
        shortcutRecorder = nil
        isPushToTalkActive = false
        consumesShortcutKeys = false
        await dispatcher?.waitUntilIdle()
        await coordinator.cancel()
    }

    /// Re-reads permissions and model readiness, and turns push-to-talk on or off to match Input
    /// Monitoring (and Accessibility, for swallowing the shortcut's keys). Never prompts and never downloads.
    func refreshStatus() async {
        inputMonitoringPermission = shortcutMonitor.permissionStatus()
        accessibilityPermission = textInserter.accessibilityStatus()
        syncPushToTalk()
        microphonePermission = await audioCapture.permissionStatus()
        formattingAvailability = formatter.availability()
        transcriptionReadiness = await transcriber.availability(for: coordinator.locale)
    }

    /// Picks how transcripts are shaped (from the next dictation on) and saves the choice.
    func selectTranscriptMode(_ mode: TranscriptMode) {
        transcriptMode = mode
        coordinator.mode = mode
        settings.transcriptMode = mode
        preferences.save(settings)
        formattingAvailability = formatter.availability()
    }

    /// Picks what is delivered to the focused app (from the next dictation on) and saves the choice.
    func selectOutputMode(_ mode: OutputMode) {
        outputMode = mode
        coordinator.outputMode = mode
        settings.outputMode = mode
        preferences.save(settings)
    }

    /// Recording needs the running event tap, so it is offered only while push-to-talk is active.
    var canChangeShortcut: Bool { isPushToTalkActive }

    /// Starts recording a new push-to-talk shortcut. Push-to-talk is suspended (a held press is released)
    /// until the held keys are let go (committed), Esc is pressed, or `cancelShortcutRecording()` is called.
    /// Does nothing unless `canChangeShortcut`, or when already recording.
    func beginShortcutRecording() {
        guard shortcutRecorder == nil, canChangeShortcut else { return }
        let capturing = shortcutMonitor.beginCapture { [weak self] input in self?.recordShortcutInput(input) }
        guard capturing else { return }
        shortcutRecorder = ShortcutRecorder()
    }

    /// Abandons a recording and keeps the current shortcut.
    func cancelShortcutRecording() {
        guard shortcutRecorder != nil else { return }
        shortcutMonitor.endCapture()
        shortcutRecorder = nil
    }

    /// Shows the system microphone prompt if the user has not decided yet. Call only from a user action.
    func requestMicrophoneAccess() async {
        microphonePermission = await audioCapture.requestPermission()
    }

    /// Shows the system Input Monitoring prompt if the user has not decided yet. Call only from a user action.
    /// A grant turns push-to-talk on immediately when macOS allows it; otherwise a later refresh picks it up.
    func requestInputMonitoringAccess() {
        inputMonitoringPermission = shortcutMonitor.requestPermission()
        syncPushToTalk()
    }

    /// Shows the system Accessibility prompt (it links to System Settings). Call only from a user action.
    /// The grant happens outside the app, so the status is picked up by a later `refreshStatus()`.
    func requestAccessibilityAccess() {
        textInserter.requestAccessibilityPermission()
    }

    /// First step of a model download: offered only when the locale's model is missing.
    /// Nothing is downloaded until `confirmModelDownload()`.
    func requestModelDownload() {
        guard transcriptionReadiness == .modelNotInstalled, modelInstall != .installing else { return }
        modelInstall = .awaitingConfirmation
    }

    func declineModelDownload() {
        guard modelInstall == .awaitingConfirmation else { return }
        modelInstall = .idle
    }

    /// Downloads and installs the on-device model from Apple, only after `requestModelDownload()`.
    /// The model is fetched from Apple's servers; audio is never sent anywhere.
    func confirmModelDownload() async {
        guard modelInstall == .awaitingConfirmation else { return }
        modelInstall = .installing
        do {
            try await transcriber.prepare(for: coordinator.locale)
            modelInstall = .idle
        } catch {
            modelInstall = .failed(error)
        }
        transcriptionReadiness = await transcriber.availability(for: coordinator.locale)
    }

    func cancelDictation() async {
        await coordinator.cancel()
    }

    /// Installs the tap only after `start()`, before `stop()`, and with Input Monitoring granted; removes it
    /// if the permission was revoked. The tap swallows the shortcut's keys only with Accessibility granted;
    /// when that grant changes, the tap is reinstalled in the matching mode (a held press is released and a
    /// recording ends).
    private func syncPushToTalk() {
        guard acceptsShortcutEvents, let dispatcher else { return }
        guard inputMonitoringPermission == .authorized else {
            shortcutMonitor.stop()
            shortcutRecorder = nil
            isPushToTalkActive = false
            consumesShortcutKeys = false
            shortcutError = nil
            return
        }
        let consumingKeys = accessibilityPermission == .authorized
        if shortcutMonitor.isRunning {
            guard consumingKeys != tapRequestedConsumingKeys else { return }
            shortcutRecorder = nil
        }
        do {
            try shortcutMonitor.start(
                consumingKeys: consumingKeys,
                onEvent: dispatcher.enqueue,
                onFailure: { [weak self] error in self?.pushToTalkFailed(error) })
            tapRequestedConsumingKeys = consumingKeys
            isPushToTalkActive = true
            consumesShortcutKeys = shortcutMonitor.consumesKeys
            shortcutError = nil
        } catch {
            isPushToTalkActive = false
            consumesShortcutKeys = false
            shortcutError = error
        }
    }

    /// The monitor has already stopped itself, which also ended any capture.
    private func pushToTalkFailed(_ error: ShortcutError) {
        isPushToTalkActive = false
        consumesShortcutKeys = false
        shortcutRecorder = nil
        shortcutError = error
    }

    private func recordShortcutInput(_ input: CaptureInput) {
        guard var recorder = shortcutRecorder else { return }
        switch recorder.handle(input) {
        case nil:
            shortcutRecorder = recorder
        case .cancel:
            cancelShortcutRecording()
        case .commit(let shortcut):
            shortcutMonitor.endCapture()
            shortcutRecorder = nil
            applyShortcut(shortcut)
        }
    }

    private func applyShortcut(_ shortcut: PushToTalkShortcut) {
        pushToTalkShortcut = shortcut
        shortcutMonitor.setShortcut(shortcut)
        settings.pushToTalkShortcut = shortcut
        preferences.save(settings)
    }

    private func deliver(_ event: ShortcutEvent) async {
        guard acceptsShortcutEvents else { return }
        await coordinator.handle(event)
    }
}
