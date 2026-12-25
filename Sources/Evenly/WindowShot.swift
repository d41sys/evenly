import CoreGraphics

/// A picture of one window.
nonisolated struct WindowShot: Sendable {
    let id: CGWindowID
    let title: String
    /// In points from the top left of the main display.
    let frame: CGRect
    let image: CGImage
    /// Pixels per point.
    let scale: Double
}
