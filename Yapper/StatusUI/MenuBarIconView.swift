import SwiftUI

/// The menu bar item's image. `MenuBarIdle` is a template image, so macOS tints it for the menu bar.
/// `MenuBarListening` is not a template (its cursor must stay blue) and carries a dark-appearance rendering
/// in the asset catalog, which is how it stays legible on both menu bar appearances.
struct MenuBarIconView: View {
    let icon: StatusPresentation.StatusIcon

    var body: some View {
        switch icon {
        case .asset(let name): Image(name)
        case .symbol(let name): Image(systemName: name)
        }
    }
}
