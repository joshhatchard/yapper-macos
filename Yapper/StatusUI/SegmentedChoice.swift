import SwiftUI

/// A segmented control that always fills the available width. The system segmented `Picker` does
/// not stretch reliably inside the `MenuBarExtra` window, so this draws equal-width segments itself.
/// Pure presentation: the selection lives in the caller's binding.
struct SegmentedChoice<Value: Hashable>: View {
    let label: String
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    /// Help text for the selected option, applied as a tooltip on the control.
    var help: ((Value) -> String)?

    @State private var hovered: Value?

    private static var cornerRadius: CGFloat { 8 }
    private static var inset: CGFloat { 2 }
    private static var segmentHeight: CGFloat { 24 }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                segment(option)
            }
        }
        .padding(Self.inset)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: Self.cornerRadius))
        .animation(.easeInOut(duration: 0.15), value: selection)
        .help(help?(selection) ?? "")
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func segment(_ option: Value) -> some View {
        let isSelected = option == selection
        return Button {
            selection = option
        } label: {
            Text(title(option))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: Self.segmentHeight)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: Self.cornerRadius - Self.inset)
                            .fill(Color.accentColor)
                    } else if hovered == option {
                        RoundedRectangle(cornerRadius: Self.cornerRadius - Self.inset)
                            .fill(.quaternary)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 ? option : (hovered == option ? nil : hovered) }
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
