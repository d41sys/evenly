import CoreGraphics

/// A box that does not sit evenly in the box around it. Every length is in points.
public struct Finding: Sendable {
    public enum Fault: Sendable {
        /// The gaps to the sides the box is near are not one gap. `even` is the gap to use.
        case gap(even: Double)
        /// The two curves do not share a centre. `inner` should be `wanted`.
        case corner(inner: Double, outer: Double, wanted: Double)
        /// In a row or a column of boxes, the gap after this one is not like the others.
        case spacing(gap: Double, others: Double)
    }

    public let fault: Fault
    /// False when it may well be meant: a corner is only read from the drawn curve.
    public let isCertain: Bool
    public let inner: CGRect
    public let outer: CGRect
    /// The gap on each side the box is near; nil on a side that something else is on, or that is far.
    public let gaps: Sides<Double?>
    /// The box after this one in a row or a column, for a fault in the gap between the two.
    public var next: CGRect?
}

/// A box that was measured, with what is wrong with it, if anything.
public struct Reading: Sendable {
    public let inner: CGRect
    public let outer: CGRect
    public let gaps: Sides<Double?>
    /// The box after this one, when what was measured is the gap between the two.
    public var next: CGRect?
    public let finding: Finding?

    /// Whether it is the same box with the same gaps, to a hundredth of a point.
    public func measures(sameAs other: Reading) -> Bool {
        func isSame(_ a: CGRect?, _ b: CGRect?) -> Bool {
            guard let a, let b else { return a == nil && b == nil }
            return [a.minX - b.minX, a.minY - b.minY, a.maxX - b.maxX, a.maxY - b.maxY].allSatisfy { abs($0) <= 0.01 }
        }
        return isSame(inner, other.inner) && isSame(outer, other.outer) && isSame(next, other.next)
            && [Side.top, .bottom, .left, .right].allSatisfy { side in
                guard let gap = gaps[side], let past = other.gaps[side] else { return gaps[side] == nil && other.gaps[side] == nil }
                return abs(gap - past) <= 0.01
            }
    }
}
