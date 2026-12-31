import CoreGraphics
import Foundation

/// The pages of an app as they were when a person took them as they are, so that only what is new or
/// worse counts from then on.
public struct AcceptedFile: Codable, Sendable {
    public static let version = 1

    public struct Box: Codable, Sendable {
        public var place: ScanFile.Entry.Place
        public var text: String?
    }

    public struct Page: Codable, Sendable {
        public var picture: ScanFile.Picture
        /// Every box that was measured, also the even ones, to know the page again by.
        public var boxes: [Box]
    }

    public var version = Self.version
    public private(set) var pages: [Page] = []

    public init() {}

    /// Nil when this version cannot read the file.
    public init?(_ data: Data) {
        guard let file = try? JSONDecoder().decode(AcceptedFile.self, from: data), file.version == Self.version else { return nil }
        self = file
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    /// Takes a page as it is, in the place of what was known of it. The other pages stay.
    public mutating func accept(_ picture: ScanFile.Picture, _ window: Comparison.Window) {
        let page = Page(picture: picture, boxes: window.boxes.map { Box(place: .init($0.reading.inner), text: $0.text.isEmpty ? nil : $0.text) })
        if let known = self.page(like: window) { pages[known] = page } else { pages.append(page) }
    }

    /// The boxes of a window whose fault is new, or worse than it was. Nil when the page is not known.
    public func new(in window: Comparison.Window) -> Set<Int>? {
        guard let page = page(like: window).map({ pages[$0] }) else { return nil }
        let comparison = Comparison(earlier: ScanFile(pictures: [page.picture]), now: [window])
        var new = Set(comparison.new.map(\.box))
        // Of boxes that look alike the comparison does not say which is which, and as many of them as had
        // this very fault may have it still. In the same place it is the same box, also when its words
        // were read in another way.
        for item in comparison.past where item.now == nil {
            var known = Ignored(item.entry)
            known.text = nil
            if let same = new.sorted().first(where: { box in
                let (reading, text) = window.boxes[box]
                guard let finding = reading.finding, known.fits(ScanFile.Entry(finding)) else { return false }
                let was = item.entry.inner.rect
                return (item.entry.text ?? "").wordsOnly == text.wordsOnly
                    || max(abs(was.midX - reading.inner.midX), abs(was.midY - reading.inner.midY)) <= 16
            }) { new.remove(same) }
        }
        for item in comparison.past {
            guard let box = item.now?.box, let finding = window.boxes[box].reading.finding else { continue }
            if finding.isCertain && !item.entry.isCertain || finding.spread > item.entry.finding.spread + 0.75 { new.insert(box) }
        }
        return new
    }

    /// The page this is, by its title and its boxes, as many pages of an app have one title. A page that
    /// may be another one is not known: the parts that all pages share, such as a sidebar, are not enough.
    /// A change adds boxes or takes some away. Where each has boxes that the other has not, they are two.
    private func page(like window: Comparison.Window) -> Int? {
        let best = pages.indices.filter { pages[$0].picture.picture == window.picture }
            .map { (page: $0, shared: shared(pages[$0].boxes, window)) }
            .max { likeness($0.shared, pages[$0.page].boxes.count, window) < likeness($1.shared, pages[$1.page].boxes.count, window) }
        guard let best, best.shared > 0 else { return nil }
        let gone = pages[best.page].boxes.count - best.shared, added = window.boxes.count - best.shared
        let most = max(2, min(4, (best.shared + gone + added) * 3 / 10))
        return best.shared > gone + added && min(gone, added) <= 1 && max(gone, added) <= most ? best.page : nil
    }

    private func likeness(_ shared: Int, _ boxes: Int, _ window: Comparison.Window) -> Double {
        Double(shared) / Double(boxes + window.boxes.count - shared)
    }

    /// How many boxes a page and a window have in common.
    private func shared(_ boxes: [Box], _ window: Comparison.Window) -> Int {
        var left = window.boxes.map { (rect: $0.reading.inner, text: $0.text.wordsOnly) }
        return boxes.count { box in
            let was = box.place.rect, text = (box.text ?? "").wordsOnly
            func fits(_ now: (rect: CGRect, text: String)) -> Bool {
                guard abs(was.width - now.rect.width) <= 8, abs(was.height - now.rect.height) <= 8 else { return false }
                // Words may be missed at one time and read at another.
                if !text.isEmpty, !now.text.isEmpty { return text == now.text }
                return max(abs(was.midX - now.rect.midX), abs(was.midY - now.rect.midY)) <= 16
            }
            guard let same = left.firstIndex(where: fits) else { return false }
            left.remove(at: same)
            return true
        }
    }
}

private extension Finding {
    /// How far apart the lengths are that should be one, in points.
    var spread: Double {
        switch fault {
        case .gap:
            let near = Side.allCases.compactMap { gaps[$0] }
            return (near.max() ?? 0) - (near.min() ?? 0)
        case .corner(let inner, _, let wanted): return abs(inner - wanted)
        case .spacing(let gap, let others): return abs(gap - others)
        }
    }
}
