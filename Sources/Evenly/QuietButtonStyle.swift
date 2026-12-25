import SwiftUI

/// The second button of the panel: as wide as the main one, with no colour of its own.
struct QuietButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, minHeight: Metrics.buttonHeight)
            .background(
                isHovered ? AnyShapeStyle(.quaternary) : AnyShapeStyle(.quinary),
                in: .rect(cornerRadius: Metrics.innerRadius))
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .animation(.snappy(duration: 0.15), value: isHovered)
            .onHover { isHovered = $0 }
    }
}
