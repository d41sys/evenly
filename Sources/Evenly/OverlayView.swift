import SwiftUI

/// The marks over the whole screen. `origin` is the screen's top left among all displays.
struct OverlayView: View {
    let model: ScanModel
    let origin: CGPoint

    var body: some View {
        MarksView(
            issues: model.issues,
            frames: model.frames.mapValues { $0.offsetBy(dx: -origin.x, dy: -origin.y) },
            hovered: model.hovered, asked: model.asked)
        .ignoresSafeArea()
    }
}
