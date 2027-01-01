import CoreGraphics
import EvenlyCore

/// What was found in an app's front window and the popups over it.
nonisolated struct Scan: Sendable {
    let shots: [WindowShot]
    private(set) var certain: [Issue] = []
    private(set) var suspected: [Issue] = []
    /// Those that are on the list of what is meant.
    private(set) var ignored: [Issue] = []
    /// What became of the faults of an earlier scan; nil when there is none of this page.
    private(set) var comparison: Comparison?
    /// How many boxes were measured against their frame in each shot, so that "nothing wrong" can be
    /// told from "nothing seen".
    let boxCounts: [Int]
    var boxCount: Int { boxCounts.reduce(0, +) }
    /// False when the words could not be read, so no box can be told from another like it.
    private(set) var hasWords = false

    /// What was measured in each shot.
    private var seen: [[Seen]]
    /// Every box of each shot, the largest first.
    private let spots: [[Spot]]
    private var ignoring: [Ignored]
    private let steps: [Double]

    @concurrent
    init(_ shots: [WindowShot], ignoring: [Ignored] = [], steps: [Double] = []) async {
        var seen: [[Seen]] = [], spots: [[Spot]] = []
        for (index, shot) in shots.enumerated() {
            let checker = Bitmap(shot.image, scale: shot.scale).map { Checker($0, steps: steps) }, readings = checker?.readings() ?? []
            spots.append(checker?.spots(readings) ?? [])
            seen.append(readings.compactMap { reading in
                let onScreen = reading.inner.offsetBy(dx: shot.frame.minX, dy: shot.frame.minY)
                let isCovered = shots[..<index].contains { $0.frame.contains(onScreen) }
                return isCovered ? nil : Seen(window: shot.id, reading: reading)
            })
        }
        self.shots = shots
        self.ignoring = ignoring
        self.steps = steps
        boxCounts = seen.map { Set($0.map(\.reading.inner)).count }
        self.seen = seen
        self.spots = spots
        group()
    }

    /// Whether there is any box to ask about, also one that is near nothing.
    var hasBoxes: Bool { spots.contains { !$0.isEmpty } }

    /// The smallest box at a place in a window.
    func spot(at place: CGPoint, in window: CGWindowID) -> Spot? {
        guard let index = shots.firstIndex(where: { $0.id == window }) else { return nil }
        return spots[index].last { $0.box.contains(place) }
    }

    /// Every box of each shot, with its words.
    var windows: [Comparison.Window] {
        zip(shots, seen).map { shot, seen in
            Comparison.Window(picture: shot.title, size: shot.frame.size, scale: shot.scale, boxes: seen.map { ($0.reading, $0.text) })
        }
    }

    /// The faults that count, and those of pages that were never accepted, which are only told. Without a
    /// file every sure fault counts.
    func judged(by accepted: AcceptedFile?) -> (count: [Issue], told: [Issue], unknown: [Int]) {
        var count: [Mark] = [], told: [Mark] = [], unknown: [Int] = []
        for (index, window) in windows.enumerated() {
            let new = accepted?.new(in: window)
            let isUnknown = accepted != nil && new == nil && boxCounts[index] > 0
            if isUnknown { unknown.append(index) }
            for (box, item) in seen[index].enumerated() {
                guard let finding = item.reading.finding, finding.isCertain, entry(finding, item).isIgnored != true,
                    new?.contains(box) ?? true else { continue }
                let mark = Mark(window: item.window, finding: finding, text: item.text)
                if isUnknown { told.append(mark) } else { count.append(mark) }
            }
        }
        let first = Issue.grouped(count)
        return (first, Issue.grouped(told, from: first.count + 1), unknown)
    }

    var file: ScanFile {
        ScanFile(pictures: zip(zip(shots, boxCounts), seen).map { pair, seen in
            let (shot, boxes) = pair
            return ScanFile.Picture(picture: shot.title, size: shot.frame.size, scale: shot.scale, boxes: boxes, findings: seen.compactMap { item in
                item.reading.finding.map { entry($0, item) }
            })
        }, steps: steps)
    }

    /// The even gaps that are none of the steps of the project.
    var offSteps: [Issue] { suspected.filter { if case .step = $0.finding.fault { true } else { false } } }

    /// Whether the same windows have the same boxes with the same gaps.
    func measures(sameAs other: Scan) -> Bool {
        shots.map(\.id) == other.shots.map(\.id) && boxCounts == other.boxCounts
            && zip(seen, other.seen).allSatisfy { mine, others in
                mine.count == others.count && zip(mine, others).allSatisfy { $0.reading.measures(sameAs: $1.reading) }
            }
    }

    /// The same scan with another list of what is meant.
    func ignoring(_ list: [Ignored]) -> Scan {
        var scan = self
        scan.ignoring = list
        scan.group()
        return scan
    }

    private func entry(_ finding: Finding, _ item: Seen) -> ScanFile.Entry {
        var entry = ScanFile.Entry(finding, text: item.text)
        // Before the words are read, a box with words would pass for one without.
        if hasWords, ignoring.contains(where: { $0.fits(entry) }) { entry.isIgnored = true }
        return entry
    }

    func entry(at place: Comparison.Place) -> ScanFile.Entry? {
        let item = seen[place.window][place.box]
        return item.reading.finding.map { entry($0, item) }
    }

    /// The same scan with the words of each box, which take longer to read than the boxes to find,
    /// and with what became of the faults of an earlier one. With `all` also the words of a window
    /// without a fault.
    func withText(since earlier: ScanFile? = nil, all: Bool = false) async -> Scan {
        let hadFaults = all || earlier?.pictures.contains { !$0.findings.isEmpty } ?? false
        var readers: [Int: TextReader] = [:]
        for index in shots.indices where hadFaults || seen[index].contains(where: { $0.reading.finding != nil }) {
            guard let reader = try? await TextReader(shots[index], boxes: seen[index].flatMap { [$0.reading.inner, $0.reading.next].compactMap(\.self) }) else { return self }
            readers[index] = reader
        }
        return named(by: readers, since: earlier)
    }

    /// The same, and says why when it takes long.
    func withTextAndNote(since earlier: ScanFile? = nil, all: Bool) async -> Scan {
        // The system prepares its text reader once for each new copy of a program.
        let note = Task {
            try await Task.sleep(for: .seconds(3))
            complain("Reading the words in the picture. The first time after an install takes a few minutes.")
        }
        defer { note.cancel() }
        return await withText(since: earlier, all: all)
    }

    /// The same scan with the words that the reader of each shot found.
    func named(by readers: [Int: TextReader], since earlier: ScanFile? = nil) -> Scan {
        var scan = self
        for (index, reader) in readers {
            for box in scan.seen[index].indices { scan.seen[index][box].read(reader) }
        }
        scan.hasWords = true
        if let earlier {
            scan.comparison = Comparison(earlier: earlier, now: scan.windows)
        }
        scan.group()
        return scan
    }

    private mutating func group() {
        var marks: [Mark] = []
        for window in seen.indices {
            for (box, item) in seen[window].enumerated() {
                guard let finding = item.reading.finding else { continue }
                let isNew = comparison?.new.contains(Comparison.Place(window: window, box: box)) ?? false
                marks.append(Mark(
                    window: item.window, finding: finding, text: item.text, isNew: isNew,
                    isIgnored: entry(finding, item).isIgnored == true))
            }
        }
        let meant = marks.filter(\.isIgnored)
        marks.removeAll(where: \.isIgnored)
        // What a fix broke comes first.
        marks = marks.filter(\.isNew) + marks.filter { !$0.isNew }
        certain = Issue.grouped(marks.filter(\.finding.isCertain))
        suspected = Issue.grouped(marks.filter { !$0.finding.isCertain }, from: certain.count + 1)
        ignored = Issue.grouped(meant, from: certain.count + suspected.count + 1)
    }
}
