import CoreGraphics
import Testing

@testable import Yapper

@Suite("KeyTapMapping")
struct KeyTapMappingTests {
    /// Side bits as the hardware sets them (IOLLEvent.h).
    static let leftShiftBit = CGEventFlags(rawValue: 0x02)
    static let rightShiftBit = CGEventFlags(rawValue: 0x04)
    static let leftOptionBit = CGEventFlags(rawValue: 0x20)
    static let rightOptionBit = CGEventFlags(rawValue: 0x40)
    static let leftControlBit = CGEventFlags(rawValue: 0x01)
    static let rightCommandBit = CGEventFlags(rawValue: 0x10)

    static let flagCases: [(CGEventFlags, Set<ModifierKey>)] = [
        (CGEventFlags(), []),
        (CGEventFlags.maskSecondaryFn, [.function]),
        (CGEventFlags([.maskShift, leftShiftBit]), [.shift]),
        (CGEventFlags([.maskShift, rightShiftBit]), [.rightShift]),
        (CGEventFlags([.maskShift, leftShiftBit, rightShiftBit]), [.shift, .rightShift]),
        (CGEventFlags([.maskAlternate, rightOptionBit]), [.rightOption]),
        (CGEventFlags([.maskSecondaryFn, .maskShift, leftShiftBit]), [.function, .shift]),
        (CGEventFlags([.maskControl, leftControlBit, .maskAlternate, leftOptionBit]), [.control, .option]),
        (CGEventFlags([.maskCommand, rightCommandBit]), [.rightCommand]),
    ]

    @Test("modifier keys come from the side-agnostic flag plus its side bit", arguments: flagCases)
    func modifiersFromFlags(flags: CGEventFlags, expected: Set<ModifierKey>) {
        #expect(ModifierKey.held(in: flags) == expected)
    }

    @Test("a modifier flag without a side bit (synthetic events) counts as the left key")
    func missingSideBitMeansLeft() {
        #expect(ModifierKey.held(in: [.maskShift, .maskCommand]) == [.shift, .command])
    }

    @Test("a side bit without its modifier flag, and every other flag, is ignored")
    func strayBitsIgnored() {
        let flags = CGEventFlags([Self.rightOptionBit, .maskAlphaShift, .maskNumericPad, .maskHelp, .maskNonCoalesced])

        #expect(ModifierKey.held(in: flags).isEmpty)
    }

    @Test("each modifier key has its own key code and side bit")
    func distinctCodesAndBits() {
        let sided = ModifierKey.allCases.compactMap(\.sideFlag)

        #expect(Set(ModifierKey.allCases.map(\.keyCode)).count == ModifierKey.allCases.count)
        #expect(Set(sided.map(\.rawValue)).count == ModifierKey.allCases.count - 1)
        for key in ModifierKey.allCases {
            let flags = key.sideFlag.map { key.eventFlag.union($0) } ?? key.eventFlag
            #expect(ModifierKey.held(in: flags) == [key])
        }
    }

    @Test("flagsChanged becomes the set of modifier keys down")
    func flagsChanged() {
        let flags = CGEventFlags([.maskSecondaryFn, .maskShift, Self.leftShiftBit])

        let event = KeyTapMapping.event(type: .flagsChanged, keyCode: 63, isAutorepeat: false, flags: flags)

        #expect(event == .key(.modifiersChanged([.function, .shift])))
    }

    @Test("key down, autorepeat and key up carry only the key code")
    func keyEvents() {
        func event(_ type: CGEventType, repeating: Bool = false) -> KeyTapEvent? {
            KeyTapMapping.event(type: type, keyCode: 45, isAutorepeat: repeating, flags: .maskSecondaryFn)
        }

        #expect(event(.keyDown) == .key(.keyDown(.n)))
        #expect(event(.keyDown, repeating: true) == .key(.keyRepeat(.n)))
        #expect(event(.keyUp) == .key(.keyUp(.n)))
    }

    @Test(
        "modifier key codes in key events and out-of-range codes are dropped",
        arguments: [Int64(ModifierKey.rightOption.keyCode.rawValue), -1, 70_000])
    func oddKeyCodesDropped(code: Int64) {
        #expect(KeyTapMapping.event(type: .keyDown, keyCode: code, isAutorepeat: false, flags: []) == nil)
    }

    @Test(
        "the system disabling the tap is reported so it can be re-enabled",
        arguments: [CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput])
    func disabledIsReported(type: CGEventType) {
        #expect(KeyTapMapping.event(type: type, keyCode: 0, isAutorepeat: false, flags: []) == .disabled)
    }

    @Test(
        "any other event type is ignored",
        arguments: [CGEventType.leftMouseDown, .scrollWheel, .otherMouseUp, .null])
    func otherEventsAreIgnored(type: CGEventType) {
        #expect(KeyTapMapping.event(type: type, keyCode: 45, isAutorepeat: false, flags: .maskShift) == nil)
    }

    @Test("the tap subscribes to modifier changes and key down/up only")
    func eventsOfInterest() {
        let expected: CGEventMask =
            1 << CGEventType.flagsChanged.rawValue | 1 << CGEventType.keyDown.rawValue
            | 1 << CGEventType.keyUp.rawValue

        #expect(KeyTapMapping.eventsOfInterest == expected)
    }

    @Test("filtering is an active HID-level tap at the head; listen-only is a passive session tap")
    func configurations() {
        let filtering = KeyTapMapping.configuration(for: .filtering)
        let listening = KeyTapMapping.configuration(for: .listenOnly)

        #expect(filtering.location == .cghidEventTap)
        #expect(filtering.placement == .headInsertEventTap)
        #expect(filtering.options == .defaultTap)
        #expect(listening.location == .cgSessionEventTap)
        #expect(listening.options == .listenOnly)
    }
}
