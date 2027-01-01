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
    private let steps: [Double]

    /// `steps` are the gaps that the project says it uses, in points. Without any, every even gap is right.
    public init(_ map: Bitmap, steps: [Double] = []) {
        self.map = map
        self.steps = steps
        // No one way sees every box. A shadow over a control leaves it whole only when the steps may
        // be larger, and a frame a little off the page is whole only by its own colour.
        boxes = BoxFinder(map: map).boxes([
            { Regions(map, tolerance: 1) }, { Regions(map, tolerance: 3) }, { Regions(map, reach: 3) },
        ])
    }

    public static func check(_ image: CGImage, scale: Double) -> [Finding] {
        Bitmap(image, scale: scale).map { Checker($0).findings() } ?? []
    }

    public func findings() -> [Finding] { readings().compactMap(\.finding) }

    /// Every box that is near its frame, also those that sit evenly in it.
    public func readings() -> [Reading] {
        // The boxes in each frame, for the gaps between them.
        var children: [Int: [Box]] = [:]
        let inFrames = boxes.indices.compactMap { index -> Reading? in
            // The boxes are the largest first, so the last one around this is the nearest.
            let box = boxes[index]
            guard let around = boxes[..<index].lastIndex(where: { $0.holds(box) }) else { return nil }
            let frame = boxes[around]
            // A circle in a circle is a drawing, a dial or a radio button.
            if box.isRound, frame.isRound || box.isHollow { return nil }
            // A small outline is an icon or an empty checkbox.
            if box.isHollow, max(box.width, box.height) <= Self.iconSize * map.scale { return nil }
            children[around, default: []].append(box)
            return reading(of: box, in: frame)
        }
        return inFrames + children.sorted { $0.key < $1.key }.flatMap { Rows(map: map, frame: boxes[$0.key], boxes: $0.value).readings() }
    }

    /// Every box there is, the largest first, with the gaps of its reading where it has one.
    public func spots(_ readings: [Reading]) -> [Spot] {
        let measured = Dictionary(readings.filter { $0.next == nil }.map { ($0.inner, $0.gaps) }, uniquingKeysWith: { first, _ in first })
        let picture = CGRect(x: 0, y: 0, width: Double(map.width) / map.scale, height: Double(map.height) / map.scale)
        let frames = boxes.indices.map { index in boxes[..<index].lastIndex { $0.holds(boxes[index]) } }
        let inFrame = Dictionary(grouping: boxes.indices, by: { frames[$0] })
        return boxes.indices.compactMap { index in
            let others = inFrame[frames[index], default: []].filter { $0 != index }.map { rect(boxes[$0]) }, box = rect(boxes[index])
            // The page itself is no box on it.
            if box.width >= picture.width - 2, box.height >= picture.height - 2 { return nil }
            return Spot(box, in: frames[index].map { rect(boxes[$0]) } ?? picture, beside: others, measured: measured[box])
        }
    }

    private func reading(of box: Box, in frame: Box) -> Reading? {
        var gaps = Sides<Double?>(top: nil, bottom: nil, left: nil, right: nil)
        for side in Side.allCases {
            let gap = box.gap(to: frame, side) / map.scale
            if gap >= 1.5, gap <= Self.near, isClear(box, frame, side) { gaps[side] = gap }
        }
        // A line along one side only is part of the frame to one designer and not to another.
        for side in Side.allCases {
            guard let gap = gaps[side], let other = gaps[side.opposite], other - gap > same,
                let line = line(beyond: frame, side), abs(gap + line - other) <= same else { continue }
            gaps[side] = gap + line
        }
        let near = Side.allCases.compactMap { gaps[$0] }
        guard near.count >= 2, let least = near.min(), let most = near.max() else { return nil }
        let isEven = most - least <= same

        func reading(_ fault: Finding.Fault?, certain: Bool) -> Reading {
            let inner = rect(box), outer = rect(frame)
            return Reading(inner: inner, outer: outer, gaps: gaps, finding: fault.map {
                Finding(fault: $0, isCertain: certain, inner: inner, outer: outer, gaps: gaps)
            })
        }
        if !isEven {
            // Only a box that fills the height of its frame is sure to be meant to sit evenly: the
            // last row in sight of a list that scrolls is not at the list's end.
            let fillsHeight = gaps.top != nil && gaps.bottom != nil
            // In the middle of the height the box shows the gap that was meant, so more or less at a
            // side is a fault in a wider nest too, and in the bar at the top or the end of a card.
            // One point there may be the line of the card.
            let isOffAtSide = fillsHeight && abs(gaps.top! - gaps.bottom!) <= same && most - least >= 2
            let isTight = most <= Self.tightest && most <= 3 * least && (least <= Self.tight || isOffAtSide)
            let isControl = box.height / map.scale <= Self.tallest
            let isCut = frame.isCutAcross || frame.isCutDown && !isOffAtSide
            let isCertain = fillsHeight && isTight && isControl && frame.isSharp && !isSelectedText(box, in: frame, gaps) && !isCut
            return reading(.gap(even: even(gaps)), certain: isCertain)
        }
        return reading(cornerFault(box, frame, gaps) ?? stepFault(frame, near), certain: false)
    }

    /// An even gap that is none of the steps. One design counts the line of the frame in its gap and another
    /// does not, so both ways are right.
    private func stepFault(_ frame: Box, _ gaps: [Double]) -> Finding.Fault? {
        guard !steps.isEmpty, frame.isSharp else { return nil }
        let gap = gaps.reduce(0, +) / Double(gaps.count), line = line(of: frame)
        func off(_ step: Double) -> Double { min(abs(step - gap), abs(step + line - gap)) }
        // An edge is known to half a pixel or so.
        guard let nearest = steps.min(by: { off($0) < off($1) }), off(nearest) > 0.75 else { return nil }
        return .step(nearest: nearest)
    }

    /// The width of the line that a box has around it, in points, or 0. Seen from the edge inward, as past
    /// the box may be a shadow.
    private func line(of box: Box) -> Double {
        let widest = max(1, Int(1.5 * map.scale)), corners = box.corners
        let round = max(corners.topLeft, corners.topRight, corners.bottomLeft, corners.bottomRight)
        let widths = Side.allCases.flatMap { side -> [Double] in
            let isRow = side == .top || side == .bottom
            let from = isRow ? box.minX : box.minY, length = isRow ? box.width : box.height
            // Where the side is straight. Of a pill that is its middle.
            let start = min(round, length / 2), straight = length - 2 * start
            // The outermost pixel may be covered in part.
            let (edge, part) = switch side {
            case .top: (Int(box.minY.rounded(.up)), box.minY.rounded(.up) - box.minY)
            case .bottom: (Int(box.maxY.rounded(.down)) - 1, box.maxY - box.maxY.rounded(.down))
            case .left: (Int(box.minX.rounded(.up)), box.minX.rounded(.up) - box.minX)
            case .right: (Int(box.maxX.rounded(.down)) - 1, box.maxX - box.maxX.rounded(.down))
            }
            let inward = side == .top || side == .left ? 1 : -1
            return (0..<5).compactMap { ray in
                let along = Int(from + start + straight * (0.1 + 0.2 * Double(ray)))
                func colour(_ depth: Int) -> UInt32? {
                    let across = edge + depth * inward, (x, y) = isRow ? (along, across) : (across, along)
                    return x >= 0 && y >= 0 && x < map.width && y < map.height ? map[x, y] : nil
                }
                guard let inside = colour(widest + 1) else { return nil }
                let width = (0...widest).prefix { colour($0).map { distance($0, inside) >= 3 } ?? false }.count
                return width == 0 || width > widest ? 0 : Double(width) + part
            }
        }.sorted()
        return widths.isEmpty ? 0 : widths[widths.count / 2] / map.scale
    }

    /// The width of a thin line that runs along the outside of one side, in points. Nil when there is
    /// none, or when it is not the same all along.
    private func line(beyond box: Box, _ side: Side) -> Double? {
        let isRow = side == .top || side == .bottom
        let from = isRow ? box.minX : box.minY, length = isRow ? box.width : box.height
        let start = switch side {
        case .top: Int(box.minY.rounded()) - 1
        case .bottom: Int(box.maxY.rounded())
        case .left: Int(box.minX.rounded()) - 1
        case .right: Int(box.maxX.rounded())
        }
        let outward = side == .top || side == .left ? -1 : 1, widest = max(1, Int(1.5 * map.scale))
        /// The colour some pixels out from the side; from -1 on it is inside the box.
        func colour(_ along: Int, _ out: Int) -> UInt32? {
            let across = start + out * outward
            let (x, y) = isRow ? (along, across) : (across, along)
            return x >= 0 && y >= 0 && x < map.width && y < map.height ? map[x, y] : nil
        }
        var line: (colour: UInt32, width: Int)?
        for ray in 0..<9 {
            let along = Int(from + length * (0.1 + 0.8 * Double(ray) / 8))
            guard let first = colour(along, 0), let inside = colour(along, -2), distance(first, inside) >= 3,
                let width = (1...widest).first(where: { colour(along, $0).map { distance($0, first) >= 3 } ?? false }),
                // Past a line is a flat colour. In a shadow it goes on changing.
                let past = colour(along, width), distance(past, colour(along, width + 2) ?? past) <= 1,
                line == nil || line!.width == width && distance(line!.colour, first) <= 3 else { return nil }
            line = (first, width)
        }
        return line.map { Double($0.width) / map.scale }
    }

    /// Whether this is the background of selected text: a square box in a round field, in the middle
    /// of its height, with letters right at its left or right edge. A button keeps its words away
    /// from its edges.
    private func isSelectedText(_ box: Box, in frame: Box, _ gaps: Sides<Double?>) -> Bool {
        guard box.isSquare, !frame.isSquare, let top = gaps.top, let bottom = gaps.bottom, abs(top - bottom) <= same
        else { return false }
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
            // A pill or a circle is a shape of its own. Where its curve ends is only known to a pixel or two.
            let isPill = inner >= min(box.width, box.height) / map.scale / 2 - 1 - 2 / map.scale
            // Past the curve of the frame the corners have nothing to follow.
            if wanted >= 0.5, gap <= Self.tight, !isPill, abs(inner - wanted) >= 2 {
                return .corner(inner: inner, outer: outer, wanted: wanted)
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
            // Not near the ends, where the frame's corner curves in the most.
            let along = Int(from + (to - from) * (0.2 + 0.6 * Double(ray) / Double(rays - 1)))
            let length = length - Int(frame.inset(side, at: Double(along) + 0.5).rounded(.up))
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
        box.rect(scale: map.scale)
    }
}
