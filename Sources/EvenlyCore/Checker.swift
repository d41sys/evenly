import CoreGraphics

/// Holds a picture of an interface to two rules: a box sits as far from every side of its frame
/// that it is near, and nested corners share a centre.
public struct Checker {
    /// The farthest a box is from a side and still near it, in points.
    static let near = 16.0
    /// The most the smallest gap and the largest gap are in a tight nest, in points. Farther in is
    /// the room of a card, which is often wider at the sides on purpose.
    static let tight = 10.0, tightest = 14.0

    /// The tallest a control is, in points. A taller box is a pane or a picture.
    static let tallest = 64.0

    /// The largest an icon drawn in lines is, in points.
    static let iconSize = 24.0

    /// The most two gaps differ and still read as one, in points: an edge is only known to the
    /// pixel, so a picture with one pixel for each point is given more.
    private var same: Double { max(0.75, 1.25 / map.scale) }

    private let map: Bitmap
    private let boxes: [Box]

    public init(_ map: Bitmap) {
        self.map = map
        // No one way sees every box. A shadow over a control leaves it whole only when the steps may
        // be larger, and a frame a little off the page is whole only by its own colour.
        boxes = BoxFinder(map: map, regions: [
            Regions(map, tolerance: 1), Regions(map, tolerance: 3), Regions(map, reach: 3),
        ]).boxes()
    }

    public static func check(_ image: CGImage, scale: Double) -> [Finding] {
        Bitmap(image, scale: scale).map { Checker($0).findings() } ?? []
    }

    /// How many boxes were seen, so that "nothing wrong" can be told from "nothing seen".
    public var boxCount: Int { boxes.count }

    public func findings() -> [Finding] {
        boxes.indices.flatMap { index -> [Finding] in
            // The boxes are the largest first, so the last one around this is the nearest.
            let box = boxes[index]
            guard let frame = boxes[..<index].last(where: { $0.holds(box) }) else { return [] }
            // A circle in a circle is a drawing, a dial or a radio button.
            if box.isRound, frame.isRound || box.isHollow { return [] }
            // A small outline is an icon or an empty checkbox.
            if box.isHollow, max(box.width, box.height) <= Self.iconSize * map.scale { return [] }
            return findings(for: box, in: frame)
        }
    }

    private func findings(for box: Box, in frame: Box) -> [Finding] {
        var gaps = Sides<Double?>(top: nil, bottom: nil, left: nil, right: nil)
        for side in Side.allCases {
            let gap = box.gap(to: frame, side) / map.scale
            if gap >= 1.5, gap <= Self.near, isClear(box, frame, side) { gaps[side] = gap }
        }
        let near = Side.allCases.compactMap { gaps[$0] }
        guard near.count >= 2, let least = near.min(), let most = near.max() else { return [] }
        let isEven = most - least <= same

        func finding(_ fault: Finding.Fault, certain: Bool) -> Finding {
            Finding(fault: fault, isCertain: certain, inner: rect(box), outer: rect(frame), gaps: gaps)
        }
        if !isEven {
            // Only a box that fills the height of its frame is sure to be meant to sit evenly: the
            // last row in sight of a list that scrolls is not at the list's end.
            let fillsHeight = gaps.top != nil && gaps.bottom != nil
            let isTight = least <= Self.tight && most <= Self.tightest && most <= 3 * least
            let isControl = box.height / map.scale <= Self.tallest
            let isCertain = fillsHeight && isTight && isControl && !isSelectedText(box) && !frame.isCut
            return [finding(.gap(even: even(gaps)), certain: isCertain)]
        }
        return cornerFault(box, frame, gaps).map { [finding($0, certain: false)] } ?? []
    }

    /// Whether this is the background of selected text: a square box with letters right at its left or
    /// right edge. A button keeps its words away from its edges.
    private func isSelectedText(_ box: Box) -> Bool {
        guard box.isSquare else { return false }
        // Past a line around the box, which would look like letters along its top and bottom.
        let margin = Int(2 * map.scale), rows = Int(box.minY) + margin..<Int(box.maxY) - margin
        guard let first = rows.first else { return false }
        func hasLetters(_ x: Int) -> Bool { rows.contains { distance(map[x, first], map[x, $0]) > 24 } }
        let left = Int(box.minX.rounded(.up)), right = Int(box.maxX) - 1
        return (0..<margin).contains { hasLetters(left + $0) || hasLetters(right - $0) }
    }

    /// The gap that would be right: the one above and below when both are known, as the height of a
    /// frame is the harder thing to change.
    private func even(_ gaps: Sides<Double?>) -> Double {
        if let top = gaps.top, let bottom = gaps.bottom { return ((top + bottom) / 2 * 2).rounded() / 2 }
        return Side.allCases.compactMap { gaps[$0] }.min() ?? 0
    }

    private func cornerFault(_ box: Box, _ frame: Box, _ gaps: Sides<Double?>) -> Finding.Fault? {
        if box.isRound || frame.isRound { return nil }
        let corners: [(Side, Side, KeyPath<Corners, Double>)] = [
            (.top, .left, \.topLeft), (.top, .right, \.topRight),
            (.bottom, .left, \.bottomLeft), (.bottom, .right, \.bottomRight),
        ]
        for (vertical, horizontal, corner) in corners {
            guard let gap = gaps[vertical], gaps[horizontal] != nil else { continue }
            let inner = box.corners[keyPath: corner] / map.scale, outer = frame.corners[keyPath: corner] / map.scale
            let wanted = outer - gap
            // A pill or a circle is a shape of its own.
            let isPill = inner >= min(box.width, box.height) / map.scale / 2 - 1
            // Past the curve of the frame the corners have nothing to follow.
            if wanted > 0, gap <= Self.tight, !isPill, abs(inner - wanted) >= 2 {
                return .corner(inner: inner.rounded(), outer: outer.rounded(), wanted: wanted.rounded())
            }
        }
        return nil
    }

    /// Whether nothing is between a side of the box and the frame: along rays from the box the
    /// colour changes no faster than in a shadow until the frame's line.
    private func isClear(_ box: Box, _ frame: Box, _ side: Side) -> Bool {
        let slack = Int((1.5 * map.scale).rounded())
        let length = Int(box.gap(to: frame, side)) - slack
        let isRow = side == .top || side == .bottom
        let from = isRow ? box.minX : box.minY, to = isRow ? box.maxX : box.maxY
        let rays = 24
        var clear = 0
        for ray in 0..<rays {
            // Not near the ends, where the frame's corner curves in.
            let along = Int(from + (to - from) * (0.2 + 0.6 * Double(ray) / Double(rays - 1)))
            var last: UInt32?
            var isRayClear = true
            // The first pixel out may be a blend of the two colours.
            for step in 1..<max(length, 2) {
                let (x, y) = switch side {
                case .top: (along, Int(box.minY) - 1 - step)
                case .bottom: (along, Int(box.maxY) + step)
                case .left: (Int(box.minX) - 1 - step, along)
                case .right: (Int(box.maxX) + step, along)
                }
                guard x >= 0, y >= 0, x < map.width, y < map.height else { break }
                let colour = map[x, y]
                if let last, distance(last, colour) > 3 { isRayClear = false; break }
                last = colour
            }
            if isRayClear { clear += 1 }
        }
        return clear * 10 >= rays * 9
    }

    private func rect(_ box: Box) -> CGRect {
        CGRect(
            x: box.minX / map.scale, y: box.minY / map.scale,
            width: box.width / map.scale, height: box.height / map.scale)
    }
}
