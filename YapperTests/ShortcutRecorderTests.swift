import Testing

@testable import Yapper

@Suite("ShortcutRecorder")
struct ShortcutRecorderTests {
    var recorder = ShortcutRecorder()

    /// Feeds each chord as a `.held` input and returns every outcome.
    mutating func feed(_ steps: [KeyChord]) -> [ShortcutRecorder.Outcome] {
        steps.compactMap { recorder.handle(.held($0)) }
    }

    func commit(_ chord: KeyChord) -> ShortcutRecorder.Outcome {
        .commit(PushToTalkShortcut(chord)!)
    }

    @Test("a new recording has nothing held")
    func startsEmpty() {
        #expect(recorder.held == .none)
    }

    @Test("held keys are shown live as they go down")
    mutating func tracksHeldKeys() {
        let chord = KeyChord(modifiers: [.control, .option], keys: [.space])

        #expect(feed([KeyChord(modifiers: [.control]), KeyChord(modifiers: [.control, .option]), chord]).isEmpty)
        #expect(recorder.held == chord)
    }

    @Test(
        "the full set held when the first key goes up is committed",
        arguments: [
            KeyChord(modifiers: [.function], keys: [.n]),
            KeyChord(modifiers: [.control, .option], keys: [.space]),
            KeyChord(keys: [.f5]),
            KeyChord(modifiers: [.rightOption]),
            KeyChord(keys: [.a, .s]),
            KeyChord(modifiers: [.function, .shift], keys: [.k]),
            KeyChord(modifiers: [.shift]),
        ])
    mutating func commitsPeakSetOnFirstRelease(peak: KeyChord) {
        var afterFirstRelease = peak
        if let key = peak.keys.first {
            afterFirstRelease.keys.remove(key)
        } else {
            afterFirstRelease.modifiers.remove(peak.modifiers.first!)
        }

        #expect(feed([peak, afterFirstRelease]) == [commit(peak)])
    }

    @Test("keys built up one at a time commit as the whole set")
    mutating func buildUpThenRelease() {
        let steps = [
            KeyChord(modifiers: [.function]),
            KeyChord(modifiers: [.function, .shift]),
            KeyChord(modifiers: [.function, .shift], keys: [.k]),
            KeyChord(modifiers: [.function], keys: [.k]),
        ]

        #expect(feed(steps) == [commit(KeyChord(modifiers: [.function, .shift], keys: [.k]))])
    }

    @Test("releasing everything at once commits the whole set")
    mutating func simultaneousRelease() {
        let chord = KeyChord(modifiers: [.function, .shift, .command], keys: [.n])

        #expect(feed([chord, .none]) == [commit(chord)])
    }

    @Test("Esc cancels, whatever is held")
    mutating func escapeCancels() {
        _ = feed([KeyChord(modifiers: [.function], keys: [.n])])

        #expect(recorder.handle(.escape) == .cancel)
    }

    @Test("a release that leaves nothing recorded is ignored and recording carries on")
    mutating func emptySetKeepsListening() {
        // A key that was down before recording began goes up: nothing was recorded yet.
        #expect(feed([.none, .none]).isEmpty)
        #expect(feed([KeyChord(keys: [.f5]), .none]) == [commit(KeyChord(keys: [.f5]))])
    }

    @Test("a key already down when recording began counts once another key changes")
    mutating func preheldKeys() {
        // Shift was held before recording began, so the first input already includes it.
        let chord = KeyChord(modifiers: [.shift, .control])

        #expect(feed([chord, KeyChord(modifiers: [.shift])]) == [commit(chord)])
    }

    @Test("repeated identical inputs change nothing")
    mutating func duplicatesIgnored() {
        let chord = KeyChord(modifiers: [.function], keys: [.n])

        #expect(feed([chord, chord, chord]).isEmpty)
        #expect(recorder.held == chord)
    }
}
