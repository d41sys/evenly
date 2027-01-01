import EvenlyCore
import SwiftUI

/// Draws each found box in red with its number, and the gaps that are off.
struct MarksView: View {
    let issues: [Issue]
    /// The place of each window in this view.
    let frames: [CGWindowID: CGRect]
    let hovered: Issue.ID?
    /// A box that the person asks about, and its window.
    var asked: (window: CGWindowID, spot: Spot)?

    var body: some View {
        Canvas { context, size in
            if let asked, let window = frames[asked.window] {
                for issue in issues { draw(issue, context) }
                draw(asked.spot, in: window, size, context)
                return
            }
            for issue in issues where issue.id != hovered { draw(issue, context) }
            guard let issue = issues.first(where: { $0.id == hovered }) else { return }
            draw(issue, context)
            // The marks of one issue have the same gaps, so the numbers are written once.
            if let mark = issue.marks.first(where: { frames[$0.window] != nil }), let window = frames[mark.window] {
                labelGaps(of: mark.finding, issue.color, in: window, size, context)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ issue: Issue, _ context: GraphicsContext) {
        var context = context
        context.opacity = asked == nil && (hovered == nil || hovered == issue.id) ? 1 : 0.25
        for mark in issue.marks {
            if let window = frames[mark.window] { draw(mark.finding, issue, in: window, context) }
        }
    }

    private func draw(_ finding: Finding, _ issue: Issue, in window: CGRect, _ context: GraphicsContext) {
        let color = issue.color
        let inner = finding.inner.offsetBy(dx: window.minX, dy: window.minY)
        for side in Side.allCases {
            guard let gap = finding.gaps[side] else { continue }
            context.fill(Path(strip(side, inner, gap)), with: .color(color.opacity(0.35)))
        }
        context.stroke(Path(inner.insetBy(dx: -0.75, dy: -0.75)), with: .color(color), lineWidth: 1.5)
        if let next = finding.next?.offsetBy(dx: window.minX, dy: window.minY) {
            context.fill(Path(space(inner, next)), with: .color(color.opacity(0.35)))
            context.stroke(Path(next.insetBy(dx: -0.75, dy: -0.75)), with: .color(color), lineWidth: 1.5)
        }

        let text = context.resolve(Text(issue.id, format: .number).font(.caption.bold().monospacedDigit()).foregroundStyle(.white))
        let size = text.measure(in: CGSize(width: 100, height: 100))
        let height = size.height + 2, width = max(size.width + 8, height)
        // On the corner that is over the box, out of the way of the gaps.
        let badge = CGRect(x: inner.maxX - width / 2, y: inner.minY - height / 2, width: width, height: height)
        context.fill(Path(roundedRect: badge, cornerRadius: height / 2), with: .color(color))
        context.draw(text, at: CGPoint(x: badge.midX, y: badge.midY))
    }

    private func strip(_ side: Side, _ inner: CGRect, _ gap: Double) -> CGRect {
        switch side {
        case .top: CGRect(x: inner.minX, y: inner.minY - gap, width: inner.width, height: gap)
        case .bottom: CGRect(x: inner.minX, y: inner.maxY, width: inner.width, height: gap)
        case .left: CGRect(x: inner.minX - gap, y: inner.minY, width: gap, height: inner.height)
        case .right: CGRect(x: inner.maxX, y: inner.minY, width: gap, height: inner.height)
        }
    }

    /// What is between two boxes of a row or a column.
    private func space(_ a: CGRect, _ b: CGRect) -> CGRect {
        b.minX >= a.maxX
            ? CGRect(x: a.maxX, y: a.minY, width: b.minX - a.maxX, height: a.height)
            : CGRect(x: a.minX, y: a.maxY, width: a.width, height: b.minY - a.maxY)
    }

    private func labelGaps(of finding: Finding, _ color: Color, in window: CGRect, _ screen: CGSize, _ context: GraphicsContext) {
        let inner = finding.inner.offsetBy(dx: window.minX, dy: window.minY)
        let outer = finding.outer.offsetBy(dx: window.minX, dy: window.minY)
        for side in Side.allCases {
            guard let gap = finding.gaps[side] else { continue }
            label(gap.short, beside: side, inner, outer, color, screen, context)
        }
        if case .spacing(let gap, _) = finding.fault, let next = finding.next?.offsetBy(dx: window.minX, dy: window.minY) {
            let space = space(inner, next)
            // Under a gap in a row, beside one in a column.
            label(gap.short, beside: next.minX >= inner.maxX ? .bottom : .right, space, space, color, screen, context)
        }
    }

    /// A box with the room on each side of it, up to the next thing there.
    private func draw(_ spot: Spot, in window: CGRect, _ screen: CGSize, _ context: GraphicsContext) {
        let color = Color.blue
        let box = spot.box.offsetBy(dx: window.minX, dy: window.minY), frame = spot.frame.offsetBy(dx: window.minX, dy: window.minY)
        context.stroke(Path(frame.insetBy(dx: -0.5, dy: -0.5)), with: .color(color.opacity(0.5)), lineWidth: 1)
        context.stroke(Path(box.insetBy(dx: -0.75, dy: -0.75)), with: .color(color), lineWidth: 1.5)
        for side in Side.allCases {
            let space = spot.spaces[side].rect.offsetBy(dx: window.minX, dy: window.minY)
            context.fill(Path(space), with: .color(color.opacity(0.25)))
            label(spot.spaces[side].gap.short, beside: side, space, space, color, screen, context, within: space)
        }
    }

    /// Writes a gap just outside the frame, as the gap itself is smaller than the number. With `within` it
    /// is written there when it fits.
    private func label(
        _ gap: String, beside side: Side, _ inner: CGRect, _ outer: CGRect, _ color: Color, _ screen: CGSize, _ context: GraphicsContext,
        within space: CGRect? = nil
    ) {
        let text = context.resolve(Text(gap).font(.callout.bold().monospacedDigit()).foregroundStyle(.white))
        let size = text.measure(in: CGSize(width: 100, height: 100))
        let width = size.width + 10, height = size.height + 4
        let isInside = space.map { side == .left || side == .right ? $0.width >= width + 4 : $0.height >= height + 4 } ?? false
        var centre = switch side {
        case _ where isInside: CGPoint(x: inner.midX, y: inner.midY)
        case .top: CGPoint(x: inner.midX, y: outer.minY - height / 2 - 4)
        case .bottom: CGPoint(x: inner.midX, y: outer.maxY + height / 2 + 4)
        case .left: CGPoint(x: outer.minX - width / 2 - 4, y: inner.midY)
        case .right: CGPoint(x: outer.maxX + width / 2 + 4, y: inner.midY)
        }
        // A window may end at the edge of the screen.
        centre.x = max(width / 2 + 2, min(centre.x, screen.width - width / 2 - 2))
        centre.y = max(height / 2 + 2, min(centre.y, screen.height - height / 2 - 2))
        let plate = CGRect(x: centre.x - width / 2, y: centre.y - height / 2, width: width, height: height)
        context.fill(Path(roundedRect: plate, cornerRadius: 5), with: .color(color))
        context.draw(text, at: centre)
    }
}
