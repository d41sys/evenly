import SwiftUI

/// A small round button with only a symbol.
struct IconButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            .frame(width: Metrics.iconButtonSize, height: Metrics.iconButtonSize)
            .background(isHovered && isEnabled ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.quinary), in: .circle)
            .contentShape(.circle)
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .animation(.snappy(duration: 0.15), value: isHovered)
            .onHover { isHovered = $0 }
    }
}
