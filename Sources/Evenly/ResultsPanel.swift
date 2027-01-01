import AppKit
import SwiftUI

/// The list, floating beside the window that was looked at. It takes no focus when it opens, or the
/// popup being looked at would close.
final class ResultsPanel: NSPanel {
    private let onClose: () -> Void

    init(model: ScanModel, onMeasure: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.onClose = onClose
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: ResultsView.width, height: 100),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        // Over the marks.
        level = NSWindow.Level(NSWindow.Level.popUpMenu.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        title = "Evenly"
        contentView = NSHostingView(rootView: ResultsView(
            model: model, onMeasure: onMeasure, onClose: onClose, onSize: { [weak self] in self?.fit($0) }))
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onClose() }

    /// Goes right of the window, or left of it, or into the corner of the screen when neither has room.
    func place(beside window: CGRect, on screen: NSScreen) {
        let room = screen.visibleFrame, margin = 12.0
        let right = window.maxX + margin, left = window.minX - margin - frame.width
        let x = if right + frame.width <= room.maxX { right } else if left >= room.minX { left } else {
            room.maxX - frame.width - margin
        }
        let top = min(max(window.maxY, room.minY + frame.height + margin), room.maxY - margin)
        setFrameTopLeftPoint(NSPoint(x: x, y: top))
    }

    /// Grows downward, and up only where the screen ends.
    private func fit(_ size: CGSize) {
        guard size != frame.size else { return }
        let lowest = screen?.visibleFrame.minY ?? -.infinity
        let y = max(frame.maxY - size.height, lowest)
        setFrame(NSRect(x: frame.minX, y: y, width: size.width, height: size.height), display: true)
        invalidateShadow()
    }
}
