import AppKit
import Foundation
import Testing

@testable import Yapper

@Suite("StatusPresentation")
struct StatusPresentationTests {
    @Test(
        "each dictation state maps to a menu-bar icon",
        arguments: [
            (DictationState.idle, StatusPresentation.StatusIcon.asset("MenuBarIdle")),
            (.recording, .asset("MenuBarListening")),
            (.transcribing, .asset("MenuBarListening")),
            (.formatting, .asset("MenuBarListening")),
            (.completedUnformatted(.failed("x")), .asset("MenuBarIdle")),
            (.completedTextOnly(.exportFailed("x")), .asset("MenuBarIdle")),
            (.completed, .asset("MenuBarIdle")),
            (.cancelled, .asset("MenuBarIdle")),
            (.failed(.emptyTranscript), .symbol("exclamationmark.triangle")),
        ])
    func icons(state: DictationState, icon: StatusPresentation.StatusIcon) {
        #expect(StatusPresentation.icon(for: state) == icon)
    }

    @Test("only failures leave the logo; they keep the warning triangle")
    func failureIsTheOnlySymbol() {
        #expect(StatusPresentation.icon(for: .idle) != StatusPresentation.icon(for: .recording))
        #expect(StatusPresentation.icon(for: .failed(.noInsertionTarget)) == .symbol("exclamationmark.triangle"))
    }

    @Test("every asset the menu-bar icons name exists in the app's catalog")
    func iconAssetsExist() {
        for name in ["MenuBarIdle", "MenuBarListening"] {
            #expect(NSImage(named: name) != nil, "\(name) is missing from Assets.xcassets")
        }
        #expect(NSImage(named: "MenuBarIdle")?.isTemplate == true)
        #expect(NSImage(named: "MenuBarListening")?.isTemplate == false)
    }

    @Test("formatting states have their own titles")
    func formattingTitles() {
        #expect(StatusPresentation.title(for: .formatting) == "Formatting…")
        #expect(
            StatusPresentation.title(for: .completedUnformatted(.unavailable(.appleIntelligenceNotEnabled)))
                .contains("without formatting"))
    }

    @Test(
        "formatting readiness tells the user what to do",
        arguments: [
            (FormattingAvailability.appleIntelligenceNotEnabled, "Apple Intelligence"),
            (.deviceNotEligible, "this Mac"),
            (.modelNotReady, "downloading"),
        ])
    func formattingReadiness(availability: FormattingAvailability, mentions: String) throws {
        #expect(try #require(StatusPresentation.formattingNote(availability)).contains(mentions))
    }

    @Test("no formatting note when the model is ready or still being checked")
    func noNoteWhenReady() {
        #expect(StatusPresentation.formattingNote(.ready) == nil)
        #expect(StatusPresentation.formattingNote(nil) == nil)
    }

    @Test("each mode has a tooltip description", arguments: TranscriptMode.allCases)
    func modeSummaries(mode: TranscriptMode) {
        #expect(!StatusPresentation.summary(for: mode).isEmpty)
    }

    @Test("each output has a tooltip description", arguments: OutputMode.allCases)
    func outputSummaries(mode: OutputMode) {
        #expect(!StatusPresentation.summary(for: mode).isEmpty)
    }

    @Test("a failed state shows its failure message")
    func failedTitleIsMessage() {
        let failure = DictationFailure.textInsertion(.unsupportedFocusedElement)
        #expect(StatusPresentation.title(for: .failed(failure)) == StatusPresentation.message(for: failure))
        #expect(StatusPresentation.title(for: .recording) == "Recording…")
    }

    @Test(
        "failure messages say what to do",
        arguments: [
            (DictationFailure.textInsertion(.accessibilityPermissionDenied), "Accessibility"),
            (.audioCapture(.permissionDenied), "Microphone"),
            (.audioCapture(.noInputDevice), "microphone"),
            (.transcription(.modelUnavailable(Locale(identifier: "en_US"))), "model"),
            (.transcription(.unsupportedLocale(Locale(identifier: "xx"))), "language"),
            (.textInsertion(.unsupportedFocusedElement), "text field"),
            (.textInsertion(.noFocusedElement), "text field"),
            (.textInsertion(.targetNoLongerFocused), "switched"),
            (.textInsertion(.secureInputActive), "password"),
            (.noInsertionTarget, "app"),
            (.emptyTranscript, "No speech"),
        ])
    func failureMessages(failure: DictationFailure, mentions: String) {
        #expect(StatusPresentation.message(for: failure).contains(mentions))
    }

    @Test(
        "readiness explains the model state",
        arguments: [
            (TranscriptionAvailability.modelNotInstalled, "download"),
            (.unsupportedLocale, "isn't supported"),
            (.unavailable, "unavailable"),
        ])
    func readiness(availability: TranscriptionAvailability, mentions: String) throws {
        let text = StatusPresentation.readiness(availability, locale: Locale(identifier: "en_AU"))
        #expect(try #require(text).contains(mentions))
    }

    @Test("no model status when ready or still being checked")
    func noReadinessWhenReadyOrChecking() {
        #expect(StatusPresentation.readiness(.ready, locale: Locale(identifier: "en_AU")) == nil)
        #expect(StatusPresentation.readiness(nil, locale: Locale(identifier: "en_AU")) == nil)
    }

    @Test("granted or still-checking permissions show nothing")
    func noPromptWhenGrantedOrChecking() {
        for permission in [StatusPresentation.Permission.inputMonitoring, .microphone, .accessibility] {
            #expect(StatusPresentation.prompt(for: permission, status: .authorized) == nil)
            #expect(StatusPresentation.prompt(for: permission, status: nil) == nil)
        }
    }

    @Test("an askable permission offers a button; a denied one points to System Settings")
    func permissionPrompts() {
        for permission in [StatusPresentation.Permission.inputMonitoring, .microphone] {
            #expect(StatusPresentation.prompt(for: permission, status: .notDetermined) == .button("Allow…"))
            #expect(
                StatusPresentation.prompt(for: permission, status: .denied)
                    == .caption("Off. Enable it in System Settings."))
        }
        #expect(StatusPresentation.prompt(for: .accessibility, status: .denied) == .button("Allow…"))
        #expect(StatusPresentation.prompt(for: .accessibility, status: .notDetermined) == .button("Allow…"))
    }

    @Test("only unresolved-but-known statuses need attention; checking does not")
    func attentionCounting() {
        #expect(StatusPresentation.attentionCount([.authorized, .authorized, .authorized]) == 0)
        #expect(StatusPresentation.attentionCount([nil, nil, nil]) == 0)
        #expect(StatusPresentation.attentionCount([.denied, nil, .authorized]) == 1)
        #expect(StatusPresentation.attentionCount([.notDetermined, .restricted, .denied]) == 3)
    }

    @Test("all allowed only when every permission is authorized")
    func allAllowed() {
        #expect(StatusPresentation.allAllowed([.authorized, .authorized, .authorized]))
        #expect(!StatusPresentation.allAllowed([.authorized, nil, .authorized]))
        #expect(!StatusPresentation.allAllowed([.authorized, .denied, .authorized]))
    }

    @Test("the attention summary agrees with the count")
    func attentionSummary() {
        #expect(StatusPresentation.attentionSummary(count: 1) == "1 needs attention")
        #expect(StatusPresentation.attentionSummary(count: 2) == "2 need attention")
    }

    @Test("permissions start expanded only when something needs action, and re-expand when more go missing")
    func expansion() {
        #expect(!StatusPresentation.defaultExpanded(attentionCount: 0))
        #expect(StatusPresentation.defaultExpanded(attentionCount: 1))
        #expect(StatusPresentation.shouldExpand(from: 0, to: 1))
        #expect(StatusPresentation.shouldExpand(from: 1, to: 2))
        #expect(!StatusPresentation.shouldExpand(from: 2, to: 1))
        #expect(!StatusPresentation.shouldExpand(from: 0, to: 0))
    }

    @Test("a listen-only tap with an ordinary key in the shortcut is explained in the Accessibility row")
    func shortcutKeysNote() {
        let fnN = PushToTalkShortcut(modifiers: [.function], keys: [.n])!
        func note(
            _ accessibility: PermissionStatus?, active: Bool = true, consumes: Bool = false,
            shortcut: PushToTalkShortcut = fnN
        ) -> String? {
            StatusPresentation.shortcutKeysNote(
                accessibility: accessibility, isPushToTalkActive: active, consumesShortcutKeys: consumes,
                shortcut: shortcut)
        }

        #expect(note(.denied) == "Without it, your shortcut's keys also reach other apps.")
        #expect(note(.authorized) == "Your shortcut's keys also reach other apps.")
        #expect(note(.authorized, consumes: true) == nil)
        #expect(note(.denied, active: false) == nil)
        #expect(note(.denied, shortcut: .default) == nil)
        #expect(note(nil) == nil)
    }

    @Test(
        "shortcut errors explain the problem",
        arguments: [
            (ShortcutError.permissionDenied, "Input Monitoring"),
            (.eventTapUnavailable, "Input Monitoring"),
            (.eventTapDisabled, "stopped"),
        ])
    func shortcutErrors(error: ShortcutError, mentions: String) {
        #expect(StatusPresentation.message(for: error).contains(mentions))
    }
}
