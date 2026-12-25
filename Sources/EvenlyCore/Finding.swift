import CoreGraphics

/// A box that does not sit evenly in the box around it. Every length is in points.
public struct Finding: Sendable {
    public enum Fault: Sendable {
        /// The gaps to the sides the box is near are not one gap. `even` is the gap to use.
        case gap(even: Double)
        /// The two curves do not share a centre. `inner` should be `wanted`.
        case corner(inner: Double, outer: Double, wanted: Double)
    }

    public let fault: Fault
    /// False when it may well be meant: a corner is only read from the drawn curve.
    public let isCertain: Bool
    public let inner: CGRect
    public let outer: CGRect
    /// The gap on each side the box is near; nil on a side that something else is on, or that is far.
    public let gaps: Sides<Double?>
}

/// A box that was measured, with what is wrong with it, if anything.
public struct Reading: Sendable {
    public let inner: CGRect
    public let outer: CGRect
    public let gaps: Sides<Double?>
    public let finding: Finding?
}
