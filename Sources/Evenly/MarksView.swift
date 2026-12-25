import EvenlyCore
import SwiftUI

/// Draws each found box in red with its number, and the gaps that are off.
struct MarksView: View {
    let issues: [Issue]
    /// The place of each window in this view.
    let frames: [CGWindowID: CGRect]
    let hovered: Issue.ID?

    var body: some View {
        Canvas { context, _ in
            for issue in issues where issue.id != hovered { draw(issue, context) }
            guard let issue = issues.first(where: { $0.id == hovered }) else { return }
            draw(issue, context)
            // The marks of one issue have the same gaps, so the numbers are written once.
            if let mark = issue.marks.first(where: { frames[$0.window] != nil }), let window = frames[mark.window] {
                labelGaps(of: mark.finding, in: window, context)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ issue: Issue, _ context: GraphicsContext) {
        var context = context
        context.opacity = hovered == nil || hovered == issue.id ? 1 : 0.25
        for mark in issue.marks {
            if let window = frames[mark.window] { draw(mark.finding, issue.id, in: window, context) }
        }
    }

    private func draw(_ finding: Finding, _ number: Int, in window: CGRect, _ context: GraphicsContext) {
        let color = finding.isCertain ? Color.red : .orange
        let inner = finding.inner.offsetBy(dx: window.minX, dy: window.minY)
        for side in Side.allCases {
            guard let gap = finding.gaps[side] else { continue }
            context.fill(Path(strip(side, inner, gap)), with: .color(color.opacity(0.35)))
        }
        context.stroke(Path(inner.insetBy(dx: -0.75, dy: -0.75)), with: .color(color), lineWidth: 1.5)

        let text = context.resolve(Text(number, format: .number).font(.caption.bold().monospacedDigit()).foregroundStyle(.white))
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

    private func labelGaps(of finding: Finding, in window: CGRect, _ context: GraphicsContext) {
        let inner = finding.inner.offsetBy(dx: window.minX, dy: window.minY)
        let outer = finding.outer.offsetBy(dx: window.minX, dy: window.minY)
        for side in Side.allCases {
            guard let gap = finding.gaps[side] else { continue }
            label(gap.short, beside: side, inner, outer, finding.isCertain ? .red : .orange, context)
        }
    }

    /// Writes a gap just outside the frame, as the gap itself is smaller than the number.
    private func label(
        _ gap: String, beside side: Side, _ inner: CGRect, _ outer: CGRect, _ color: Color, _ context: GraphicsContext
    ) {
        let text = context.resolve(Text(gap).font(.callout.bold().monospacedDigit()).foregroundStyle(.white))
        let size = text.measure(in: CGSize(width: 100, height: 100))
        let width = size.width + 10, height = size.height + 4
        let centre = switch side {
        case .top: CGPoint(x: inner.midX, y: outer.minY - height / 2 - 4)
        case .bottom: CGPoint(x: inner.midX, y: outer.maxY + height / 2 + 4)
        case .left: CGPoint(x: outer.minX - width / 2 - 4, y: inner.midY)
        case .right: CGPoint(x: outer.maxX + width / 2 + 4, y: inner.midY)
        }
        let plate = CGRect(x: centre.x - width / 2, y: centre.y - height / 2, width: width, height: height)
        context.fill(Path(roundedRect: plate, cornerRadius: 5), with: .color(color))
        context.draw(text, at: centre)
    }
}
