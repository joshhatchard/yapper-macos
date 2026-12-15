import Testing

@testable import Yapper

/// The real adapter, exercised only along paths that never create an event tap. Installing a tap needs
/// Input Monitoring (and Accessibility to filter) and watches the real keyboard, so `start` is verified
/// manually (docs/ARCHITECTURE.md, Manual verification).
@MainActor
@Suite("CoreGraphicsKeyTap")
struct CoreGraphicsKeyTapTests {
    @Test("constructing and stopping the real tap never installs anything")
    func constructionIsInert() {
        let tap = CoreGraphicsKeyTap()

        #expect(!tap.isInstalled)
        tap.stop()
        #expect(!tap.isInstalled)
    }

    @Test("re-enabling without an installed tap reports failure instead of creating one")
    func reenableWithoutTapFails() {
        let tap = CoreGraphicsKeyTap()

        #expect(!tap.reenable())
        #expect(!tap.isInstalled)
    }
}
