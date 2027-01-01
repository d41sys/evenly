import CoreGraphics

/// Any box that was found, with how far it is from what is next to it. Every length is in points.
public struct Spot: Sendable, Equatable {
    /// What is between a side of the box and the next thing there: a box beside it in the same frame, or
    /// the frame.
    public struct Space: Sendable, Equatable {
        public let gap: Double
        /// Where it is, as wide as the two are beside each other.
        public let rect: CGRect
    }

    public let box: CGRect
    /// The box around it, or the whole picture.
    public let frame: CGRect
    public let spaces: Sides<Space>

    init(_ box: CGRect, in frame: CGRect, beside others: [CGRect], measured: Sides<Double?>?) {
        self.box = box
        self.frame = frame
        func space(_ side: Side) -> Space {
            let isRow = side == .left || side == .right
            func start(_ rect: CGRect) -> Double { isRow ? rect.minY : rect.minX }
            func end(_ rect: CGRect) -> Double { isRow ? rect.maxY : rect.maxX }
            func gap(to other: CGRect) -> Double {
                switch side {
                case .top: box.minY - other.maxY
                case .bottom: other.minY - box.maxY
                case .left: box.minX - other.maxX
                case .right: other.minX - box.maxX
                }
            }
            // Those that touch may be read half a point into each other.
            let beside = others.filter { min(end($0), end(box)) - max(start($0), start(box)) >= 1 && gap(to: $0) >= -1 }
            let next = beside.min { gap(to: $0) < gap(to: $1) }
            let toFrame = switch side {
            case .top: box.minY - frame.minY
            case .bottom: frame.maxY - box.maxY
            case .left: box.minX - frame.minX
            case .right: frame.maxX - box.maxX
            }
            var (from, to) = (start(box), end(box)), width = measured?[side] ?? max(toFrame, 0)
            if measured?[side] == nil, let next, gap(to: next) < toFrame {
                (from, to) = (max(start(next), from), min(end(next), to))
                width = max(gap(to: next), 0)
            }
            let rect = switch side {
            case .top: CGRect(x: from, y: box.minY - width, width: to - from, height: width)
            case .bottom: CGRect(x: from, y: box.maxY, width: to - from, height: width)
            case .left: CGRect(x: box.minX - width, y: from, width: width, height: to - from)
            case .right: CGRect(x: box.maxX, y: from, width: width, height: to - from)
            }
            return Space(gap: width, rect: rect)
        }
        spaces = Sides(top: space(.top), bottom: space(.bottom), left: space(.left), right: space(.right))
    }
}
