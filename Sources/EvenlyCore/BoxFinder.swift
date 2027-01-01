import Dispatch
import Synchronization

/// Finds the rounded rectangles among the areas of a picture.
struct BoxFinder {
    /// The smallest side of a box, in points. Under it are letters, ticks and dots.
    static let smallest = 14.0

    let map: Bitmap

    /// `splits` are ways to split the picture into areas. Each keeps a number for every pixel, so it is
    /// made, looked at and let go of on its own, all at the same time.
    func boxes(_ splits: [@Sendable () -> Regions]) -> [Box] {
        let parts = Mutex([(areas: [Box], holes: [Box])](repeating: ([], []), count: splits.count))
        DispatchQueue.concurrentPerform(iterations: splits.count) { index in
            let regions = splits[index]()
            let found = (boxes(in: regions), holes(in: regions))
            parts.withLock { $0[index] = found }
        }
        let found = parts.withLock { $0 }
        func largestFirst(_ boxes: [Box]) -> [Box] { boxes.sorted { $0.width * $0.height > $1.width * $1.height } }
        var all = joined(largestFirst(found.flatMap(\.areas))).map { withLine(refined($0)) }
        for hole in largestFirst(found.flatMap(\.holes)) {
            guard let same = all.firstIndex(where: { isSame($0, hole) }) else { all.append(hole); continue }
            // The areas tell more exactly where a box ends, but a line around it may not be one of them.
            let more = Side.allCases.map { all[same].gap(to: hole, $0) }
            if more.min()! > 1, more.max()! - more.min()! <= 1 { all[same] = hole }
        }
        for index in all.indices { all[index].isSharp = all[index].isSharp || Side.allCases.allSatisfy(isBreak(all[index])) }
        return largestFirst(all)
    }

    private func isSame(_ a: Box, _ b: Box) -> Bool {
        [a.minX - b.minX, a.minY - b.minY, a.maxX - b.maxX, a.maxY - b.maxY].allSatisfy { abs($0) <= 2 * map.scale }
    }

    /// The boxes that areas go around. A line around a box, and what is inside it, may be in many pieces
    /// where a corner touches them, and the area outside is still whole.
    private func holes(in regions: Regions) -> [Box] {
        let least = Int(Self.smallest * map.scale)
        return regions.areas.indices.flatMap { label -> [Box] in
            let area = regions.areas[label]
            guard area.maxX - area.minX - 1 >= least, area.maxY - area.minY - 1 >= least else { return [] }
            return regions.holes(in: label, width: map.width, least: least).compactMap { hole in
                box(hole.area, left: hole.left, right: hole.right, tolerance: -regions.tolerance)
                    .flatMap { Side.allCases.allSatisfy(isBreak($0)) ? trimmed($0) : nil }
            }
        }
    }

    /// Takes off the part of the outermost pixels that the box does not cover.
    private func trimmed(_ box: Box) -> Box {
        let x = Int(box.minX + box.maxX) / 2, y = Int(box.minY + box.maxY) / 2
        func empty(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Double {
            guard x + dx >= 0, y + dy >= 0, x + dx < map.width, y + dy < map.height else { return 0 }
            let outside = map[x + dx, y + dy], whole = distance(map[x - dx, y - dy], outside), part = distance(map[x, y], outside)
            return whole >= 8 ? max(0, 1 - Double(part) / Double(whole)) : 0
        }
        var box = box
        box.minY += empty(x, Int(box.minY), 0, -1)
        box.maxY -= empty(x, Int(box.maxY) - 1, 0, 1)
        box.minX += empty(Int(box.minX), y, -1, 0)
        box.maxX -= empty(Int(box.maxX) - 1, y, 1, 0)
        return box
    }

    private func boxes(in regions: Regions) -> [Box] {
        let least = Int(Self.smallest * map.scale)
        return regions.areas.indices.compactMap { label in
            let area = regions.areas[label]
            guard area.maxX - area.minX + 1 >= least, area.maxY - area.minY + 1 >= least else { return nil }
            return box(of: label, in: regions)
        }
    }

    /// The box an area draws, or nil when its outline is not a rounded rectangle. A line around a
    /// box and the box's own fill both have that outline, whatever is drawn on top of them.
    private func box(of label: Int, in regions: Regions) -> Box? {
        let area = regions.areas[label]
        var left = [Int](repeating: 0, count: area.maxY - area.minY + 1), right = left
        for y in left.indices {
            let row = (y + area.minY) * map.width
            guard let first = (area.minX...area.maxX).first(where: { regions.labels[row + $0] == label }),
                let last = (area.minX...area.maxX).last(where: { regions.labels[row + $0] == label })
            else { return nil }
            left[y] = first - area.minX
            right[y] = area.maxX - last
        }
        return box(area, left: left, right: right, tolerance: regions.tolerance)
    }

    /// The same from how far each row starts in from the left and from the right. The tolerance is that of
    /// the area, and negative for a hole in it.
    private func box(_ area: Regions.Area, left: [Int], right: [Int], tolerance: Int) -> Box? {
        let half = min(area.maxX - area.minX + 1, area.maxY - area.minY + 1) / 2
        guard hasEdge(area), let topLeft = radius(left.prefix(half)), let topRight = radius(right.prefix(half)),
            let bottomLeft = radius(left.suffix(half).reversed()),
            let bottomRight = radius(right.suffix(half).reversed()),
            straight(left.dropFirst(half).dropLast(half)), straight(right.dropFirst(half).dropLast(half))
        else { return nil }
        // A curve covers pixels in part. Which of them are counted to an area depends on how far its colour
        // is from the one outside, and each that is not makes the corner look rounder.
        let share = 1 - 2 * min(1, Double(abs(tolerance)) / Double(max(contrast(area), 1)))
        // Those that fit the area and the page go to the page, which comes first as it is the larger.
        let extra = tolerance < 0 ? -2 * share : 2 * abs(share)
        func exact(_ radius: Double) -> Double { radius == 0 ? 0 : max(0, radius - extra) }
        return Box(
            minX: Double(area.minX), minY: Double(area.minY), maxX: Double(area.maxX + 1), maxY: Double(area.maxY + 1),
            corners: Corners(topLeft: exact(topLeft), topRight: exact(topRight), bottomLeft: exact(bottomLeft), bottomRight: exact(bottomRight)),
            isHollow: isHollow(area), isSharp: false
        )
    }

    /// Whether the colour jumps at the sides. In a soft shadow it only creeps, one level at a time,
    /// and in a steep gradient it changes as fast inside the area as at its sides.
    private func hasEdge(_ area: Regions.Area) -> Bool {
        let x = (area.minX + area.maxX) / 2, y = (area.minY + area.maxY) / 2
        let sides = [(area.minX, y, -1, 0), (area.maxX, y, 1, 0), (x, area.minY, 0, -1), (x, area.maxY, 0, 1)]
        /// The change of colour between two places `from` and `to` pixels out from a side, negative
        /// inside the box; nil past the picture.
        func change(_ side: (Int, Int, Int, Int), from: Int = 0, to: Int) -> Int? {
            let (x, y, dx, dy) = side
            let nearX = x + from * dx, nearY = y + from * dy, farX = x + to * dx, farY = y + to * dy
            guard min(nearX, farX) >= 0, max(nearX, farX) < map.width,
                min(nearY, farY) >= 0, max(nearY, farY) < map.height else { return nil }
            return distance(map[nearX, nearY], map[farX, farY])
        }
        // The first pixel out may be a blend, and the second may be past a thin line. A divider may end
        // at the very middle of a side in the colour of what is around the box.
        let aside = Int(2 * map.scale)
        return sides.allSatisfy { x, y, dx, dy in
            [0, -aside, aside].contains { step in
                (1...2).contains { (change((x + step * abs(dy), y + step * abs(dx), dx, dy), to: $0) ?? 3) >= 3 }
            }
        }
            // Past its border a box is flat, if only for a ring of two pixels. Something may be drawn
            // at some of the sides, so one is enough.
            && sides.contains { side in (2...3).contains { (change(side, from: -$0, to: -$0 - 2) ?? 0) <= 2 } }
    }

    /// How far the colour at the edge of an area is from the one outside it, at the top.
    private func contrast(_ area: Regions.Area) -> Int {
        let x = (area.minX + area.maxX) / 2
        return area.minY >= 2 ? distance(map[x, area.minY + 1], map[x, area.minY - 2]) : 255
    }

    /// Whether the colour jumps at a side of a box, in its middle or beside it, as what is around the box may
    /// be a picture. In a shadow the colour goes on changing outside of the box, nearly as fast.
    private func isBreak(_ box: Box) -> (Side) -> Bool {
        { side in
            let x = Int(box.minX + box.maxX) / 2, y = Int(box.minY + box.maxY) / 2, aside = Int(2 * map.scale)
            let (atX, atY, dx, dy) = switch side {
            case .top: (x, Int(box.minY.rounded()), 0, -1)
            case .bottom: (x, Int(box.maxY.rounded()) - 1, 0, 1)
            case .left: (Int(box.minX.rounded()), y, -1, 0)
            case .right: (Int(box.maxX.rounded()) - 1, y, 1, 0)
            }
            return [0, -aside, aside].contains { isBreak(atX + $0 * abs(dy), atY + $0 * abs(dx), dx, dy) }
        }
    }

    /// The same at one place, on the last pixel of the box in the direction that leads out of it.
    private func isBreak(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Bool {
        /// The colour this far out of the box; nil past the picture.
        func colour(_ out: Int) -> UInt32? {
            let x = x + out * dx, y = y + out * dy
            return x >= 0 && y >= 0 && x < map.width && y < map.height ? map[x, y] : nil
        }
        guard let near = colour(1), let next = colour(2), let far = colour(3), let edge = colour(0), let inside = colour(-1)
        else { return true }
        // Where it gets steadily darker for three pixels inward, this is the rim of a shadow.
        if let deeper = colour(-2) {
            let inward = [distance(near, edge), distance(edge, inside), distance(inside, deeper)]
            let least = inward.min()!, most = inward.max()!
            if least >= 2 || least == 1 && most <= 6, distance(near, deeper) >= inward.reduce(0, +) - 2 { return false }
        }
        // A shadow changes with every pixel, each time by nearly as much. A line that runs along the box
        // changes once.
        let steps = [distance(near, next), distance(next, far)], least = steps.min()!, most = steps.max()!
        let drift = least == 0 || most > 3 * least + 3 ? 0 : most
        guard drift > 0 else { return max(distance(near, edge), distance(near, inside)) > 2 }
        // A shadow gets darker toward its box. Where the colour turns back, the shadow has ended and any
        // jump is the edge. Where it goes on, a jump has to be larger than the next steps of a shadow.
        func isBack(_ colour: UInt32) -> Bool {
            min(distance(colour, next), distance(colour, far)) < distance(colour, near)
        }
        let toEdge = distance(near, edge), toInside = distance(near, inside)
        if toEdge > 2 * drift + 2 || toInside > 3 * drift + 2 { return true }
        // The edge itself may be a blend, or have the colour of the shadow next to it.
        return (toEdge == 0 || isBack(edge)) && isBack(inside) && max(toEdge, toInside) > max(drift, 2)
    }

    private func isHollow(_ area: Regions.Area) -> Bool {
        let y = (area.minY + area.maxY) / 2, outside = area.minX - 3
        guard outside >= 0 else { return false }
        return distance(map[(area.minX + area.maxX) / 2, y], map[outside, y]) <= 4
    }

    /// The radius of a corner from how far each row starts in from the side, from the top row on.
    /// A quarter circle leaves (1 - pi/4) r² of its square empty. Nil when it is no such curve.
    private func radius(_ drawn: some Collection<Int>) -> Double? {
        // A curve only runs outward. Where a row starts farther in than the one before it, the corner
        // of a box inside touches the curve there and covers it. The curve goes on where it is seen
        // again, or stays as it was when a line across the box hides the rest.
        var insets = drawn.map(Double.init), covered: Set<Int> = []
        var row = 1
        while row < insets.count {
            defer { row += 1 }
            let last = insets[row - 1]
            guard insets[row] - last > map.scale else { continue }
            let next = insets[row...].firstIndex { $0 <= last + map.scale } ?? insets.count
            let end = next < insets.count ? insets[next] : last
            for hidden in row..<next {
                insets[hidden] = last + (end - last) * Double(hidden - row + 1) / Double(next - row + 1)
                covered.insert(hidden)
            }
            row = next
        }
        let empty = insets.reduce(0, +)
        let radius = (empty / (1 - Double.pi / 4)).squareRoot()
        // With less than half of it in sight it may be any shape.
        guard Double(covered.count) <= max(2 * map.scale, radius / 2) else { return nil }
        var wrong = 0.0, worst = 0.0
        for (row, inset) in insets.enumerated() where !covered.contains(row) {
            let up = radius - Double(row) - 0.5
            let curve = up > 0 ? radius - (radius * radius - up * up).squareRoot() : 0
            let off = abs(inset - curve)
            wrong += off
            // The first rows of a curve are nearly flat, where half a pixel moves the start far.
            if row >= 2 { worst = max(worst, off) }
        }
        let average = wrong / Double(max(insets.count - covered.count, 1))
        return worst <= 1.5 * map.scale && average <= 0.75 * map.scale ? radius : nil
    }

    private func straight(_ insets: some Collection<Int>) -> Bool {
        insets.count { $0 > 1 } * 50 <= insets.count
    }

    /// Makes one box of a line and the fill inside it. `boxes` is the largest first.
    private func joined(_ boxes: [Box]) -> [Box] {
        var kept: [Box] = []
        for box in boxes {
            let isFill = kept.contains { outer in
                guard outer.holds(box) else { return false }
                let gaps = Side.allCases.map { box.gap(to: outer, $0) }
                return gaps.allSatisfy { $0 <= 2 * map.scale } && gaps.max()! - gaps.min()! <= 1
                    && (gaps.max()! == 0 || Side.allCases.allSatisfy(isBreak(outer)))
            }
            if !isFill { kept.append(box) }
        }
        return kept
    }

    /// Moves each edge out by the part of the next pixel the box covers, seen in how far that
    /// pixel's colour is from what is outside to what is inside.
    private func refined(_ box: Box) -> Box {
        let x = Int(box.minX + box.maxX) / 2, y = Int(box.minY + box.maxY) / 2
        var box = box
        box.minY -= covered(x, Int(box.minY), 0, -1)
        box.maxY += covered(x, Int(box.maxY) - 1, 0, 1)
        box.minX -= covered(Int(box.minX), y, -1, 0)
        box.maxX += covered(Int(box.maxX) - 1, y, 1, 0)
        return box
    }

    /// Takes in the thin line around a box. The line is often no area of its own: where it bends it
    /// is a blend of colours, which cuts it into four pieces.
    private func withLine(_ box: Box) -> Box {
        let x = Int(box.minX + box.maxX) / 2, y = Int(box.minY + box.maxY) / 2
        let most = Int((1.5 * map.scale).rounded(.up))
        let starts = [
            (x, Int(box.minY.rounded()) - 1, 0, -1), (x, Int(box.maxY.rounded()), 0, 1),
            (Int(box.minX.rounded()) - 1, y, -1, 0), (Int(box.maxX.rounded()), y, 1, 0),
        ]
        // A line has one colour all around. The shadow past it may come so close to that colour that no
        // edge is between them. A single pixel may also be a blend, which is between the colours next to
        // it, where a line stands out from both at two sides or more.
        let even = starts.compactMap { line($0.0, $0.1, $0.2, $0.3, most, within: 1) }
        // A faint shadow also ends in the same colours all around, so the box has to end before it.
        let isRing = Side.allCases.allSatisfy(isBreak(box)) && even.count == 4 && even.max()! - even.min()! <= 1 && (even.min()! >= 2 || starts.count(where: standsOut) >= 2)
            && starts.allSatisfy { distance(map[$0.0, $0.1], map[starts[0].0, starts[0].1]) <= 1 }
        let widths = isRing ? [Int](repeating: even.min()!, count: 4) : starts.compactMap { line($0.0, $0.1, $0.2, $0.3, most) }
        guard widths.count == 4, let least = widths.min(), let widest = widths.max(), widest - least <= 1 else { return box }
        let width = Double(widths.reduce(0, +)) / 4, unlined = box
        var box = box
        box.minX -= width
        box.minY -= width
        box.maxX += width
        box.maxY += width
        // Past a line the colour is flat. What goes on changing is a shadow.
        guard isRing || Side.allCases.allSatisfy(isBreak(box)) else { return unlined }
        for corner in [\Corners.topLeft, \.topRight, \.bottomLeft, \.bottomRight] where box.corners[keyPath: corner] >= 1 {
            box.corners[keyPath: corner] += width
        }
        box.isSharp = isRing
        return box
    }

    /// Whether a pixel next to a box is farther from its colour than the pixel after it.
    private func standsOut(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Bool {
        let inside = map[x - dx, y - dy]
        return distance(inside, map[x, y]) > distance(inside, map[x + dx, y + dy]) + 2
    }

    /// How many pixels of one colour come next in a direction; nil when that is more than `most`.
    private func line(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int, _ most: Int, within: Int = 6) -> Int? {
        guard x >= 0, y >= 0, x < map.width, y < map.height else { return nil }
        for step in 1...most {
            let nextX = x + step * dx, nextY = y + step * dy
            guard nextX >= 0, nextY >= 0, nextX < map.width, nextY < map.height else { return nil }
            if distance(map[x, y], map[nextX, nextY]) > within { return step }
        }
        return nil
    }

    private func covered(_ x: Int, _ y: Int, _ dx: Int, _ dy: Int) -> Double {
        let farX = x + 2 * dx, farY = y + 2 * dy
        guard farX >= 0, farY >= 0, farX < map.width, farY < map.height else { return 0 }
        let inside = map[x, y], edge = map[x + dx, y + dy], outside = map[farX, farY]
        let whole = distance(inside, outside), part = distance(edge, outside)
        guard whole >= 8, part + distance(edge, inside) <= whole + 4 else { return 0 }
        return min(Double(part) / Double(whole), 1)
    }
}
