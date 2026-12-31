import CoreGraphics

/// The gaps between boxes that stand in a row or a column of one frame.
struct Rows {
    /// The fewest boxes in a row: with three gaps, two that agree say what the third should be.
    static let fewest = 4
    /// Farther apart than this, in points, boxes are parts of a page and not of one row.
    static let widest = 32.0

    let map: Bitmap
    let frame: Box
    let boxes: [Box]

    func readings() -> [Reading] {
        guard boxes.count >= Self.fewest else { return [] }
        return readings(isRow: true) + readings(isRow: false)
    }

    private func readings(isRow: Bool) -> [Reading] {
        let sorted = boxes.sorted { start($0, !isRow) < start($1, !isRow) }
        var used = Set<Int>(), found: [Reading] = []
        for first in sorted.indices where !used.contains(first) {
            let box = sorted[first]
            let alike = sorted.indices[first...]
                .prefix { start(sorted[$0], !isRow) - start(box, !isRow) <= map.scale / 2 }
                .filter { !used.contains($0) && abs(end(sorted[$0], !isRow) - end(box, !isRow)) <= map.scale / 2 }
                // Buttons are as wide as their words. A box that is taller than the others in a column
                // is another thing, such as the details of the one above it.
                .filter { isRow || abs(sorted[$0].height - box.height) <= map.scale / 2 }
            used.formUnion(alike)
            let row = alike.map { sorted[$0] }.sorted { start($0, isRow) < start($1, isRow) }
            for part in parts(of: row, isRow) where part.count >= Self.fewest { found += compare(part, isRow) }
        }
        return found
    }

    /// The row cut where something else is between two boxes, or nothing for a long way.
    private func parts(of row: [Box], _ isRow: Bool) -> [[Box]] {
        var parts: [[Box]] = []
        for box in row {
            if let last = parts.last?.last, isClear(last, box, isRow) {
                parts[parts.count - 1].append(box)
            } else {
                parts.append([box])
            }
        }
        return parts
    }

    /// One reading for each gap when they agree, or for the one that does not. Nothing when more than
    /// one differs, as that is a pattern.
    private func compare(_ row: [Box], _ isRow: Bool) -> [Reading] {
        let gaps = zip(row, row.dropFirst()).map { (start($1, isRow) - end($0, isRow)) / map.scale }
        // An edge is known to half a pixel or so, and a gap has two.
        let agree = max(0.5, 1 / map.scale), differ = max(1, 2 / map.scale)
        func reading(_ index: Int, _ fault: Finding.Fault?) -> Reading {
            let inner = row[index].rect(scale: map.scale), next = row[index + 1].rect(scale: map.scale)
            let outer = frame.rect(scale: map.scale)
            let none = Sides<Double?>(top: nil, bottom: nil, left: nil, right: nil)
            return Reading(inner: inner, outer: outer, gaps: none, next: next, finding: fault.map {
                Finding(fault: $0, isCertain: false, inner: inner, outer: outer, gaps: none, next: next)
            })
        }
        if gaps.max()! - gaps.min()! <= agree { return gaps.indices.map { reading($0, nil) } }
        for index in gaps.indices {
            var others = gaps
            let gap = others.remove(at: index)
            guard let least = others.min(), let most = others.max(), most - least <= agree else { continue }
            let usual = others.reduce(0, +) / Double(others.count)
            // A gap twice as wide is where one group ends and the next begins, and one half as wide
            // holds a pair together.
            guard abs(gap - usual) >= differ - 0.05, usual >= 1.5, gap < 1.95 * usual, usual < 1.95 * gap else { return [] }
            return [reading(index, .spacing(gap: gap, others: usual))]
        }
        return []
    }

    /// Whether nothing is between two boxes: along every ray from one to the other the colour stays. A
    /// heading over a part of a list may be as short as one word.
    private func isClear(_ a: Box, _ b: Box, _ isRow: Bool) -> Bool {
        let from = Int(end(a, isRow).rounded(.up)) + 1, to = Int(start(b, isRow)) - 1
        guard Double(to - from) <= Self.widest * map.scale, to >= from - 2 else { return false }
        guard to > from else { return true }
        // The corners belong to the edge.
        let low = Int(start(a, !isRow) + map.scale), high = Int(end(a, !isRow) - map.scale)
        return stride(from: low, through: high, by: max(1, Int(map.scale))).allSatisfy { across in
            func colour(_ along: Int) -> UInt32 { isRow ? map[along, across] : map[across, along] }
            return (from..<to).allSatisfy { distance(colour($0), colour($0 + 1)) <= 3 }
        }
    }

    private func start(_ box: Box, _ isRow: Bool) -> Double { isRow ? box.minX : box.minY }
    private func end(_ box: Box, _ isRow: Bool) -> Double { isRow ? box.maxX : box.maxY }
}
