import Testing

@testable import Yapper

@Suite("ShortcutPresentation")
struct ShortcutPresentationTests {
    @Test("the row and recording flow use short, fixed copy")
    func fixedCopy() {
        #expect(ShortcutPresentation.title == "Push to talk")
        #expect(ShortcutPresentation.changeTitle == "Change…")
        #expect(ShortcutPresentation.recordingPrompt == "Hold your new shortcut…")
        #expect(ShortcutPresentation.changeUnavailableHelp.contains("Input Monitoring"))
    }

    @Test("the instruction names the current shortcut")
    func instruction() {
        #expect(ShortcutPresentation.instruction(for: .default) == "Hold fn + Shift to dictate.")
        #expect(
            ShortcutPresentation.instruction(for: PushToTalkShortcut(modifiers: [.control, .option], keys: [.space])!)
                == "Hold Control + Option + Space to dictate.")
    }

    @Test("a single plain printable key gets a warning")
    func plainKeyWarning() {
        #expect(
            ShortcutPresentation.warning(for: PushToTalkShortcut(keys: [.n])!)
                == "Typing N will start dictation instead.")
        #expect(
            ShortcutPresentation.warning(for: PushToTalkShortcut(keys: [.space])!)
                == "Typing Space will start dictation instead.")
    }

    @Test(
        "every other shortcut has no warning",
        arguments: [
            PushToTalkShortcut.default, PushToTalkShortcut(modifiers: [.function], keys: [.n])!,
            PushToTalkShortcut(keys: [.f5])!, PushToTalkShortcut(modifiers: [.rightOption])!,
            PushToTalkShortcut(keys: [.a, .s])!,
        ])
    func noWarning(shortcut: PushToTalkShortcut) {
        #expect(ShortcutPresentation.warning(for: shortcut) == nil)
    }
}
