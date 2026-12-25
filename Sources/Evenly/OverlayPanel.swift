import AppKit
import SwiftUI

/// A clear sheet over one screen that lets every press through.
final class OverlayPanel: NSPanel {
    init(model: ScanModel, screen: NSScreen, origin: CGPoint) {
        super.init(
            contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isReleasedWhenClosed = false
        contentView = NSHostingView(rootView: OverlayView(model: model, origin: origin))
        setFrame(screen.frame, display: false)
    }

    override var canBecomeKey: Bool { false }
}
