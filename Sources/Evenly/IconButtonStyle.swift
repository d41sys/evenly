import SwiftUI

/// A small round button with only a symbol.
struct IconButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            .frame(width: Metrics.iconButtonSize, height: Metrics.iconButtonSize)
            .background(isHovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.quinary), in: .circle)
            .contentShape(.circle)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .animation(.snappy(duration: 0.15), value: isHovered)
            .onHover { isHovered = $0 }
    }
}
