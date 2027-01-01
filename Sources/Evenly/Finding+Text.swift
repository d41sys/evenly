import CoreGraphics
import EvenlyCore

nonisolated extension Finding {
    /// The gap on each side the box is near, such as "Top 4 · Bottom 8 · Left 4".
    var measured: String {
        switch fault {
        case .gap, .step:
            let sides: [(String, Double?)] = [
                ("Top", gaps.top), ("Bottom", gaps.bottom), ("Left", gaps.left), ("Right", gaps.right),
            ]
            return sides.compactMap { name, gap in gap.map { "\(name) \($0.short)" } }.joined(separator: " · ")
        case .corner(let inner, let outer, _):
            return "Inner radius \(inner.rounded().short) · Outer \(outer.rounded().short)"
        case .spacing(let gap, let others):
            return "Gap \(gap.short) · Others \(others.short)"
        }
    }

    /// Whether a place in the window is on the box, or on the next one when the gap between the two is off.
    func covers(_ place: CGPoint) -> Bool {
        inner.contains(place) || next?.contains(place) == true
    }

    var advice: String {
        switch fault {
        case .gap(let even): "Should be \(even.short) on each side"
        case .corner(_, _, let wanted): "Inner radius should be \(wanted.rounded().short)"
        case .spacing(_, let others): "Should be \(others.short) like the others"
        case .step(let nearest): "None of the steps of the project. The nearest is \(nearest.short)"
        }
    }

    var place: String {
        next.map { "between \(name(inner)) and \(name($0))" } ?? name(inner)
    }

    private func name(_ box: CGRect) -> String {
        "box \(box.width.short)×\(box.height.short) at (\(box.minX.short), \(box.minY.short))"
    }
}

nonisolated extension BinaryFloatingPoint {
    /// To the nearest half point, without a needless ".0".
    var short: String {
        let half = (Double(self) * 2).rounded() / 2
        return half == half.rounded() ? String(Int(half)) : String(half)
    }
}
