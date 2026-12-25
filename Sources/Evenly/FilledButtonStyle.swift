import SwiftUI

/// The one main button of the panel, as wide as it.
struct FilledButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: Metrics.buttonHeight)
            .background(.tint, in: .rect(cornerRadius: Metrics.innerRadius))
            .brightness(isHovered ? 0.06 : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .animation(.snappy(duration: 0.15), value: isHovered)
            .onHover { isHovered = $0 }
    }
}
