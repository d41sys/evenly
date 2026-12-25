import CoreGraphics
import EvenlyCore

nonisolated extension Finding {
    /// The gap on each side the box is near, such as "Top 4 · Bottom 8 · Left 4".
    var measured: String {
        switch fault {
        case .gap:
            let sides: [(String, Double?)] = [
                ("Top", gaps.top), ("Bottom", gaps.bottom), ("Left", gaps.left), ("Right", gaps.right),
            ]
            return sides.compactMap { name, gap in gap.map { "\(name) \($0.short)" } }.joined(separator: " · ")
        case .corner(let inner, let outer, _):
            return "Inner radius \(inner.rounded().short) · Outer \(outer.rounded().short)"
        }
    }

    var advice: String {
        switch fault {
        case .gap(let even): "Should be \(even.short) on each side"
        case .corner(_, _, let wanted): "Inner radius should be \(wanted.rounded().short)"
        }
    }

    var place: String {
        "box \(inner.width.short)×\(inner.height.short) at (\(inner.minX.short), \(inner.minY.short))"
    }
}

nonisolated extension BinaryFloatingPoint {
    /// To the nearest half point, without a needless ".0".
    var short: String {
        let half = (Double(self) * 2).rounded() / 2
        return half == half.rounded() ? String(Int(half)) : String(half)
    }
}
