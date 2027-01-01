import CoreGraphics
import Foundation

/// What became of the faults of an earlier scan. A fault is only fixed when its box was found again
/// and is even now on every side it was measured on.
public struct Comparison: Sendable {
    public enum Fate: String, Sendable, Codable {
        case fixed
        case stillThere = "still there"
        /// The page is another one, or the box changed too much to be sure of it.
        case notSeen = "not seen"
    }

    /// A box of the scan now, by its window and its place in that window's list.
    public struct Place: Hashable, Sendable {
        public let window: Int, box: Int

        public init(window: Int, box: Int) {
            (self.window, self.box) = (window, box)
        }
    }

    public struct Past: Sendable {
        public let picture: String
        public let entry: ScanFile.Entry
        public let fate: Fate
        /// The box it was found again as.
        public let now: Place?
    }

    public struct Window: Sendable {
        public let picture: String
        let size: CGSize
        let scale: Double
        public let boxes: [(reading: Reading, text: String)]

        public init(picture: String, size: CGSize, scale: Double, boxes: [(reading: Reading, text: String)]) {
            self.picture = picture
            self.size = size
            self.scale = scale
            self.boxes = boxes
        }
    }

    public private(set) var past: [Past] = []
    /// The faults that were not there before.
    public private(set) var new: Set<Place> = []
    /// The pictures whose window has another size now, where a page may be laid out in another way.
    public private(set) var resized: [(picture: String, was: CGSize, now: CGSize)] = []

    public init(earlier: ScanFile, now windows: [Window]) {
        let partners = Self.partners(of: earlier.pictures, in: windows)
        var known: Set<Place> = []
        for (picture, partner) in zip(earlier.pictures, partners) {
            let boxes = partner.map { windows[$0].boxes } ?? []
            let was = CGSize(width: picture.width, height: picture.height)
            // A fix may change a window by a few points.
            if let now = partner.map({ windows[$0].size }), abs(now.width - was.width) > 16 || abs(now.height - was.height) > 16 {
                resized.append((picture.picture, was, now))
            }
            for (entry, box) in zip(picture.findings, Self.matches(of: picture.findings, in: boxes)) {
                let place = partner.flatMap { window in box.map { Place(window: window, box: $0) } }
                var fate = box.map { Self.fate(of: entry, now: boxes[$0].reading) } ?? .notSeen
                // With fewer pixels a small fault cannot be seen, which does not make it even.
                if fate == .fixed, let partner, windows[partner].scale != picture.scale { fate = .notSeen }
                // A corner is looked at only when the gaps are even, and a step only when the corner is right,
                // so this one is not new either. Gaps that were made even are, when they are no step.
                let wasHidden = switch box.flatMap({ boxes[$0].reading.finding?.fault }) {
                case .corner: fate == .fixed && entry.evenGap != nil
                case .step: fate == .fixed && entry.corner != nil
                default: false
                }
                if fate == .stillThere || wasHidden, let place { known.insert(place) }
                past.append(Past(picture: picture.picture, entry: entry, fate: fate, now: fate == .notSeen ? nil : place))
            }
        }
        for (window, seen) in windows.enumerated() {
            for (box, item) in seen.boxes.enumerated() where item.reading.finding != nil {
                let place = Place(window: window, box: box)
                if !known.contains(place) { new.insert(place) }
            }
        }
    }

    private static func fate(of entry: ScanFile.Entry, now: Reading) -> Fate {
        switch now.finding?.fault {
        case .gap where entry.evenGap != nil: return .stillThere
        case .corner where entry.corner != nil: return .stillThere
        case .spacing: return .stillThere
        case .step where entry.nearestStep != nil: return .stillThere
        // A corner that is off hides what the gap is like.
        case .corner where entry.nearestStep != nil: return .notSeen
        // Uneven gaps hide what the corner is like.
        case .gap: return .notSeen
        // The gaps of a row are read only when they agree, or when one of them does not.
        case nil where entry.spacing != nil: return .fixed
        default:
            let sides = Side.allCases.filter { entry.gaps[$0.rawValue] != nil }
            // The same gap is no step now either. The edge of its frame is only not as sharp.
            if entry.nearestStep != nil, sides.allSatisfy({ abs((now.gaps[$0] ?? .infinity) - entry.gaps[$0.rawValue]!) <= 0.25 }) { return .notSeen }
            // The check never finds a fault with fewer than two sides.
            return sides.count >= 2 && sides.allSatisfy { now.gaps[$0] != nil } ? .fixed : .notSeen
        }
    }

    /// The window now for each earlier one: the one of the same name, or the only one left. Of
    /// several with one name it is the one that has the most of the earlier faults' boxes.
    private static func partners(of earlier: [ScanFile.Picture], in now: [Window]) -> [Int?] {
        func name(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? "" }
        var left = Array(now.indices), unsure: Set<Int> = []
        var partners = [Int?](repeating: nil, count: earlier.count)
        // Those without a fault take what the others leave.
        for index in earlier.indices.sorted(by: { (earlier[$0].findings.isEmpty ? 1 : 0, $0) < (earlier[$1].findings.isEmpty ? 1 : 0, $1) }) {
            let picture = earlier[index]
            let fitting = left.filter { name(now[$0].picture) == name(picture.picture) }.map { window in
                let boxes = now[window].boxes
                let fates = matches(of: picture.findings, in: boxes).enumerated().map { entry, box in
                    box.map { fate(of: picture.findings[entry], now: boxes[$0].reading) }
                }
                let isSameSize = abs(now[window].size.width - picture.width) <= 1 && abs(now[window].size.height - picture.height) <= 1
                return (window: window, fates: fates, score: 2 * fates.count { $0 != nil } + (isSameSize ? 1 : 0))
            }
            guard let most = fitting.map(\.score).max() else { continue }
            let best = fitting.filter { $0.score == most }
            if best.allSatisfy({ $0.fates == best[0].fates }) {
                partners[index] = best[0].window
                left.removeAll { $0 == best[0].window }
            } else {
                unsure.insert(index)
            }
        }
        let alone = partners.indices.filter { partners[$0] == nil }
        if alone.count == 1, left.count == 1, !unsure.contains(alone[0]) { partners[alone[0]] = left[0] }
        return partners
    }

    /// The box each earlier fault is now, no box twice. Nil where none fits, or where two fit alike
    /// and only one of them is even.
    private static func matches(of entries: [ScanFile.Entry], in boxes: [(reading: Reading, text: String)]) -> [Int?] {
        var matches = [Int?](repeating: nil, count: entries.count)
        let fitting = entries.map { entry in
            boxes.indices.filter { fits(entry, boxes[$0].reading, boxes[$0].text) }
                .map { (box: $0, distance: distance(entry.inner.rect, boxes[$0].reading.inner)) }
                .sorted { $0.distance < $1.distance }
        }
        var taken: Set<Int> = []
        // The surest first, so that a box that stayed in its place is not given to another fault.
        for index in entries.indices.sorted(by: { (fitting[$0].first?.distance ?? .infinity, $0) < (fitting[$1].first?.distance ?? .infinity, $1) }) {
            let free = fitting[index].filter { !taken.contains($0.box) }
            guard let best = free.first else { continue }
            let alike = free.filter { best.distance > 4 || $0.distance < best.distance + 8 }
            let fates = Set(alike.map { fate(of: entries[index], now: boxes[$0.box].reading) })
            guard fates.count == 1 else { continue }
            taken.insert(best.box)
            matches[index] = best.box
        }
        return matches
    }

    /// Whether a box may be the earlier one. A fix changes its size by a few points and moves what is
    /// under it.
    private static func fits(_ entry: ScanFile.Entry, _ reading: Reading, _ text: String) -> Bool {
        let was = entry.inner.rect, frame = entry.outer.rect
        // A box of a grid is in a row and in a column.
        let wasRow = entry.spacing.map { $0.next.rect.minX >= was.maxX }, isRow = reading.next.map { $0.minX >= reading.inner.maxX }
        guard wasRow == isRow, abs(was.width - reading.inner.width) <= 8, abs(was.height - reading.inner.height) <= 8,
            words(entry.text ?? "") == words(text) else { return false }
        if !words(text).isEmpty { return true }
        return distance(was, reading.inner) <= 16 && abs(frame.width - reading.outer.width) <= 16
            && abs(frame.height - reading.outer.height) <= 16
    }

    private static func words(_ text: String) -> String {
        var parts = text.lowercased().split(separator: " ")
        // The cross that closes a tag is read as a sign at one time and as a letter at another.
        if parts.count > 1, let last = parts.last, ["x", "\u{445}"].contains(last) { parts.removeLast() }
        return parts.joined().filter { $0.isLetter || $0.isNumber }
    }

    private static func distance(_ a: CGRect, _ b: CGRect) -> Double {
        max(abs(a.midX - b.midX), abs(a.midY - b.midY))
    }
}
