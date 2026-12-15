import Testing

@testable import Yapper

@Suite("PushToTalkGesture")
struct PushToTalkGestureTests {
    var gesture = PushToTalkGesture(shortcut: .default)

    static let none = KeyChord.none
    static let fnOnly = KeyChord(modifiers: [.function])
    static let shiftOnly = KeyChord(modifiers: [.shift])
    static let both = KeyChord(modifiers: [.function, .shift])

    static let fnN = PushToTalkShortcut(modifiers: [.function], keys: [.n])!
    static let f5 = PushToTalkShortcut(keys: [.f5])!

    mutating func feed(_ chords: [KeyChord]) -> [ShortcutEvent] {
        chords.compactMap { gesture.update($0) }
    }

    @Test(
        "holding fn and Shift presses once, whichever goes down first",
        arguments: [[fnOnly, both], [shiftOnly, both], [both]])
    mutating func pressesOnceInAnyOrder(sequence: [KeyChord]) {
        #expect(feed(sequence) == [.pressed])
        #expect(gesture.isHeld)
    }

    @Test(
        "letting go of either key releases once",
        arguments: [[fnOnly, none], [shiftOnly, none], [none]])
    mutating func releasesWhenEitherGoesUp(release: [KeyChord]) {
        _ = gesture.update(Self.both)

        #expect(feed(release) == [.released])
        #expect(!gesture.isHeld)
    }

    @Test(
        "each shortcut presses when all its keys are down and releases when any goes up",
        arguments: [
            KeyChord(modifiers: [.function], keys: [.n]),
            KeyChord(modifiers: [.control, .option], keys: [.space]),
            KeyChord(keys: [.f5]),
            KeyChord(modifiers: [.rightOption]),
            KeyChord(keys: [.a, .s]),
            KeyChord(modifiers: [.function, .shift], keys: [.k]),
            KeyChord(modifiers: [.function, .control, .option, .shift, .command]),
        ])
    func matchesConfiguredKeys(chord: KeyChord) throws {
        var gesture = PushToTalkGesture(shortcut: try #require(PushToTalkShortcut(chord)))
        var partial = chord
        if let key = chord.keys.first {
            partial.keys.remove(key)
        } else {
            partial.modifiers.remove(chord.modifiers.first!)
        }

        #expect(gesture.update(partial) == nil)
        #expect(gesture.update(chord) == .pressed)
        #expect(gesture.update(chord) == nil)
        #expect(gesture.update(partial) == .released)
    }

    @Test("fn + N presses on N's key-down and releases on either key")
    mutating func fnN() {
        gesture = PushToTalkGesture(shortcut: Self.fnN)

        #expect(gesture.update(Self.fnOnly) == nil)
        #expect(gesture.update(KeyChord(modifiers: [.function], keys: [.n])) == .pressed)
        #expect(gesture.update(KeyChord(keys: [.n])) == .released)
    }

    @Test("a single key presses alone but not with a modifier held, so Shift + F5 stays free")
    mutating func singleKey() {
        gesture = PushToTalkGesture(shortcut: Self.f5)

        #expect(gesture.update(KeyChord(modifiers: [.shift], keys: [.f5])) == nil)
        #expect(gesture.update(Self.none) == nil)
        #expect(gesture.update(KeyChord(keys: [.f5])) == .pressed)
        #expect(gesture.update(Self.none) == .released)
    }

    @Test("Right Option alone ignores Left Option, and the other way round")
    func sidesAreDistinct() throws {
        var right = PushToTalkGesture(shortcut: try #require(PushToTalkShortcut(modifiers: [.rightOption])))
        var left = PushToTalkGesture(shortcut: try #require(PushToTalkShortcut(modifiers: [.option])))

        #expect(right.update(KeyChord(modifiers: [.option])) == nil)
        #expect(left.update(KeyChord(modifiers: [.rightOption])) == nil)
        #expect(right.update(KeyChord(modifiers: [.rightOption])) == .pressed)
    }

    @Test("an extra modifier blocks the start, so an app's larger chord never dictates")
    mutating func extraModifierDoesNotPress() {
        let withCommand = KeyChord(modifiers: [.function, .shift, .command])
        let withOption = KeyChord(modifiers: [.function, .shift, .option])

        #expect(feed([withCommand, withOption]).isEmpty)
    }

    @Test("an extra ordinary key does not block the start, so a missed key-up never disables push-to-talk")
    mutating func extraOrdinaryKeyStillPresses() {
        gesture = PushToTalkGesture(shortcut: Self.fnN)

        #expect(gesture.update(KeyChord(modifiers: [.function], keys: [.j, .n])) == .pressed)
    }

    @Test("extra keys pressed and released while held neither release nor press again")
    mutating func extraKeysWhileHeldAreIgnored() {
        let withCommand = KeyChord(modifiers: [.function, .shift, .command])
        let withJ = KeyChord(modifiers: [.function, .shift], keys: [.j])

        let sequence = [Self.fnOnly, Self.both, withCommand, withJ, Self.both, Self.shiftOnly, Self.none]

        #expect(feed(sequence) == [.pressed, .released])
    }

    @Test("fn or Shift alone never presses fn + Shift")
    mutating func singleKeyNeverPresses() {
        #expect(feed([Self.fnOnly, Self.none, Self.shiftOnly, Self.none]).isEmpty)
    }

    @Test("pressing again after a release starts a new hold")
    mutating func secondHoldPressesAgain() {
        #expect(feed([Self.both, Self.fnOnly, Self.both, Self.none]) == [.pressed, .released, .pressed, .released])
    }

    @Test("reset while held releases once; reset when idle does nothing")
    mutating func resetReleasesOnlyWhenHeld() {
        #expect(gesture.reset() == nil)
        _ = gesture.update(Self.both)

        #expect(gesture.reset() == .released)
        #expect(gesture.reset() == nil)
        #expect(!gesture.isHeld)
    }

    @Test("changing the shortcut while held releases the old press exactly once")
    mutating func changeWhileHeldReleases() {
        _ = gesture.update(Self.both)

        #expect(gesture.change(to: Self.fnN) == .released)
        #expect(!gesture.isHeld)
        #expect(gesture.shortcut == Self.fnN)
        #expect(gesture.update(Self.none) == nil)
    }

    @Test("after a change, keys still down do not press until the new shortcut is formed again")
    mutating func changeDoesNotPressHeldKeys() throws {
        _ = gesture.update(Self.both)
        _ = gesture.change(to: try #require(PushToTalkShortcut(modifiers: [.function])))

        #expect(gesture.update(Self.both) == nil)
        #expect(gesture.update(Self.fnOnly) == .pressed)
        #expect(gesture.update(Self.none) == .released)
    }

    @Test("changing the shortcut while idle emits nothing")
    mutating func changeWhileIdle() {
        #expect(gesture.change(to: Self.f5) == nil)
    }
}
