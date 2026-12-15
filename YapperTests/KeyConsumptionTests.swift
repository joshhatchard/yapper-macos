import Testing

@testable import Yapper

@Suite("KeyConsumption")
struct KeyConsumptionTests {
    var consumption = KeyConsumption()

    @Test("modifier changes always pass, whatever is claimed", arguments: [KeyClaim.none, .keys([.n]), .all])
    mutating func modifiersPass(claim: KeyClaim) {
        #expect(consumption.disposition(for: .modifiersChanged([.function, .shift]), claim: claim) == .pass)
    }

    @Test("with nothing claimed every key event passes")
    mutating func unclaimedPasses() {
        for input in [KeyInput.keyDown(.n), .keyRepeat(.n), .keyUp(.n)] {
            #expect(consumption.disposition(for: input, claim: .none) == .pass)
        }
    }

    @Test("a claimed key's down, repeats and up are all swallowed")
    mutating func claimedKeystrokeIsSwallowed() {
        #expect(consumption.disposition(for: .keyDown(.n), claim: .keys([.n])) == .consume)
        #expect(consumption.disposition(for: .keyRepeat(.n), claim: .keys([.n])) == .consume)
        #expect(consumption.disposition(for: .keyUp(.n), claim: .keys([.n])) == .consume)
        #expect(consumption.swallowed.isEmpty)
    }

    @Test("keys outside the claim pass even while it is active")
    mutating func otherKeysPass() {
        #expect(consumption.disposition(for: .keyDown(.j), claim: .keys([.n])) == .pass)
        #expect(consumption.disposition(for: .keyRepeat(.j), claim: .keys([.n])) == .pass)
        #expect(consumption.disposition(for: .keyUp(.j), claim: .keys([.n])) == .pass)
    }

    @Test("a swallowed key stays swallowed through its key-up after the claim ends")
    mutating func keyUpFollowsKeyDown() {
        _ = consumption.disposition(for: .keyDown(.n), claim: .keys([.n]))

        #expect(consumption.disposition(for: .keyRepeat(.n), claim: .none) == .consume)
        #expect(consumption.disposition(for: .keyUp(.n), claim: .none) == .consume)
        #expect(consumption.disposition(for: .keyDown(.n), claim: .none) == .pass)
    }

    @Test("a key whose key-down got through gets its key-up through too, but its repeats are swallowed")
    mutating func keyDownBeforeClaimStaysPaired() {
        #expect(consumption.disposition(for: .keyDown(.a), claim: .none) == .pass)
        // S completes A + S: A is now claimed.
        #expect(consumption.disposition(for: .keyDown(.s), claim: .keys([.a, .s])) == .consume)

        #expect(consumption.disposition(for: .keyRepeat(.a), claim: .keys([.a, .s])) == .consume)
        #expect(consumption.disposition(for: .keyUp(.a), claim: .keys([.a, .s])) == .pass)
        #expect(consumption.disposition(for: .keyUp(.s), claim: .none) == .consume)
    }

    @Test("while recording, every ordinary key is swallowed")
    mutating func recordingClaimsEverything() {
        for key in [KeyCode.a, .f5, .escape, .space] {
            #expect(consumption.disposition(for: .keyDown(key), claim: .all) == .consume)
            #expect(consumption.disposition(for: .keyUp(key), claim: .none) == .consume)
        }
    }

    @Test("forgetting keys that are no longer down lets their next keystroke through whole")
    mutating func forgetReleased() {
        _ = consumption.disposition(for: .keyDown(.n), claim: .keys([.n]))
        _ = consumption.disposition(for: .keyDown(.k), claim: .keys([.k]))

        consumption.forgetReleased(stillDown: [.k])

        #expect(consumption.swallowed == [.k])
        #expect(consumption.disposition(for: .keyDown(.n), claim: .none) == .pass)
        #expect(consumption.disposition(for: .keyUp(.n), claim: .none) == .pass)
    }
}
