import CoreGraphics
import Testing

@testable import EvenlyCore

/// Faults put into drawn pictures one at a time, each beside the same picture without it. The marks in
/// `answers.json` are only what the detector once saw; these also tell what it misses.
struct SeededFaultsTests {
    struct Case: CustomTestStringConvertible {
        let name: String
        /// The gaps of the box: above, below and on the left, in points.
        let clean: [Double], fault: [Double]
        var frame = Shape(rect: CGRect(x: 40, y: 40, width: 280, height: 0), radius: 12, white: 0.93)
        var box = Shape(rect: CGRect(x: 0, y: 0, width: 90, height: 24), radius: 6, white: 0.75)
        var scale = 2.0
        /// False when it is wide enough to be meant, and so only a suspect.
        var isSure = true
        /// Drawn over the box and the frame.
        var over: [Shape] = []
        /// Why the detector does not see the fault yet.
        var missed: String?
        /// Why the box is not measured yet in the picture without the fault.
        var unmeasured: String?

        var testDescription: String { name }

        func shapes(_ gaps: [Double]) -> [Shape] {
            var frame = frame, box = box
            frame.rect.size.height = box.rect.height + gaps[0] + gaps[1]
            box.rect.origin = CGPoint(x: frame.rect.minX + gaps[2], y: frame.rect.minY + gaps[0])
            return [frame, box] + over
        }
    }

    private static let line = Shape(rect: CGRect(x: 40, y: 40, width: 280, height: 0), radius: 12, white: 0.97, line: 0.8)
    private static let roundLine = Shape(rect: CGRect(x: 40, y: 40, width: 240, height: 0), radius: 16, white: 0.97, line: 0.75)
    private static let faint = Shape(rect: CGRect(x: 40, y: 40, width: 280, height: 0), radius: 12, white: 0.984)
    private static let square = Shape(rect: CGRect(x: 40, y: 40, width: 280, height: 0), radius: 0, white: 0.93)
    private static let card = Shape(rect: CGRect(x: 40, y: 40, width: 280, height: 0), radius: 8, white: 0.93)

    /// What makes a frame of this height the bar at the top of a card: square lower corners, a line
    /// and the rest of the card.
    private static func cardBody(_ height: Double) -> [Shape] {
        [(40.0, height - 8, 8.0, 8.0, 0.93), (312, height - 8, 8, 8, 0.93), (40, height, 280, 1, 0.8), (40, height + 1, 280, 50, 0.93)].map {
            Shape(rect: CGRect(x: $0.0, y: 40 + $0.1, width: $0.2, height: $0.3), radius: 0, white: $0.4)
        }
    }
    private static let round = Shape(rect: CGRect(x: 40, y: 40, width: 280, height: 0), radius: 16, white: 0.93)

    private static func box(_ width: Double, _ height: Double, radius: Double, white: Double = 0.75) -> Shape {
        Shape(rect: CGRect(x: 0, y: 0, width: width, height: height), radius: radius, white: white)
    }

    static let cases: [Case] = [
        // One point more on one side, for each usual gap.
        Case(name: "2, one more below", clean: [2, 2, 2], fault: [2, 3, 2], box: box(90, 24, radius: 10)),
        Case(name: "3, one more below", clean: [3, 3, 3], fault: [3, 4, 3], box: box(90, 24, radius: 9)),
        Case(name: "4, one more below", clean: [4, 4, 4], fault: [4, 5, 4]),
        Case(name: "4, one more above", clean: [4, 4, 4], fault: [5, 4, 4]),
        Case(name: "4, one more on the left", clean: [4, 4, 4], fault: [4, 4, 5]),
        Case(name: "6, one more below", clean: [6, 6, 6], fault: [6, 7, 6]),
        Case(name: "6, one more on the left", clean: [6, 6, 6], fault: [6, 6, 7]),
        Case(name: "8, one more below", clean: [8, 8, 8], fault: [8, 9, 8]),
        Case(name: "8, one less on the left", clean: [8, 8, 8], fault: [8, 8, 7]),
        Case(name: "10, one more below", clean: [10, 10, 10], fault: [10, 11, 10]),
        // The room of a card, which is often wider on some sides on purpose. Past 16 a box is not near.
        Case(name: "12, more below", clean: [12, 12, 12], fault: [12, 16, 12], isSure: false),
        Case(name: "16, less above", clean: [16, 16, 16], fault: [12, 16, 16], isSure: false),
        Case(name: "16, less on the left", clean: [16, 16, 16], fault: [16, 16, 12], isSure: false),
        // In the middle of the height, so the gap at the side is the one that is off.
        Case(name: "9, four more on the left", clean: [9, 9, 9], fault: [9, 9, 13]),
        Case(name: "11, two more on the left", clean: [11, 11, 11], fault: [11, 11, 13]),
        Case(name: "13, two less on the left", clean: [13, 13, 13], fault: [13, 13, 11]),
        Case(name: "12, one more on the left", clean: [12, 12, 12], fault: [12, 12, 13], isSure: false),
        Case(name: "12, three more on the left", clean: [12, 12, 12], fault: [12, 12, 15], isSure: false),
        Case(name: "11 above and 13 below", clean: [11, 11, 11], fault: [11, 13, 11], isSure: false),
        Case(name: "the bar at the top of a card", clean: [9, 9, 9], fault: [9, 9, 13], frame: card, over: cardBody(42)),
        Case(name: "the bar at the top of a card, one more on the left", clean: [9, 9, 9], fault: [9, 9, 10], frame: card, isSure: false, over: cardBody(42)),
        Case(name: "a line that is not at the end of the bar", clean: [9, 9, 9], fault: [9, 11, 9], frame: card, isSure: false, over: cardBody(44)),
        // Two and more points.
        Case(name: "4 above and 8 below", clean: [6, 6, 6], fault: [4, 8, 6]),
        Case(name: "4 on the left of 8", clean: [8, 8, 8], fault: [8, 8, 4]),
        Case(name: "9 on the left of 6", clean: [6, 6, 6], fault: [6, 6, 9]),
        // Other frames.
        Case(name: "a frame with a line", clean: [4, 4, 4], fault: [4, 6, 4], frame: line),
        Case(name: "a faint frame", clean: [4, 4, 4], fault: [4, 6, 4], frame: faint),
        Case(name: "a square frame", clean: [6, 6, 6], fault: [6, 8, 6], frame: square, box: box(90, 24, radius: 0)),
        Case(name: "a rounder frame", clean: [4, 4, 4], fault: [4, 6, 4], frame: round, box: box(90, 24, radius: 12)),
        Case(name: "a line across the frame", clean: [6, 6, 6], fault: [6, 9, 6], frame: Shape(rect: CGRect(x: 40, y: 40, width: 280, height: 0), radius: 10, white: 0.93),
            over: [Shape(rect: CGRect(x: 200, y: 58, width: 120, height: 1), radius: 0, white: 1)]),
        // Other boxes.
        Case(name: "a swatch", clean: [6, 6, 6], fault: [6, 6, 9], box: box(20, 20, radius: 6, white: 0.3)),
        Case(name: "the smallest box", clean: [4, 4, 4], fault: [4, 6, 4], box: box(15, 15, radius: 4, white: 0.3)),
        Case(name: "a pill", clean: [4, 4, 4], fault: [4, 7, 4], frame: round, box: box(90, 24, radius: 12)),
        Case(name: "a dark button", clean: [5, 5, 5], fault: [5, 7, 5], box: box(90, 26, radius: 7, white: 0.1)),
        Case(name: "a tall control", clean: [8, 8, 8], fault: [8, 10, 8], box: box(120, 56, radius: 6)),
        Case(name: "a pane", clean: [8, 8, 8], fault: [8, 12, 8], box: box(200, 80, radius: 6), isSure: false),
        Case(name: "a button close to the colour of its frame", clean: [4, 4, 4], fault: [4, 6, 4], box: box(90, 24, radius: 6, white: 0.91)),
        // One pixel for each point.
        Case(name: "4 at 1x, two more below", clean: [4, 4, 4], fault: [4, 6, 4], scale: 1),
        Case(name: "6 at 1x, two less on the left", clean: [6, 6, 6], fault: [6, 6, 4], scale: 1),
        // The corner of the box comes so close that it cuts the ground of the frame in two.
        Case(name: "a line at 1x", clean: [4, 4, 4], fault: [4, 6, 4], frame: line, scale: 1),
        Case(name: "a line at 1x, close to the curve", clean: [3, 3, 3], fault: [3, 6, 3], frame: line, scale: 1),
        Case(name: "a line, close to a large curve", clean: [4, 4, 4], fault: [4, 4, 8], frame: roundLine, box: box(60, 24, radius: 6)),
        Case(name: "a line at 1x, close to a large curve", clean: [4, 4, 4], fault: [4, 4, 8], frame: roundLine, box: box(60, 24, radius: 6), scale: 1),
        Case(name: "a frame five levels from the page at 1x", clean: [4, 4, 4], fault: [4, 7, 4],
            frame: Shape(rect: CGRect(x: 40, y: 40, width: 280, height: 0), radius: 12, white: 250 / 255), scale: 1),
        Case(name: "a faint frame at 1x", clean: [4, 4, 4], fault: [4, 6, 4], frame: faint, scale: 1),
        Case(name: "a rounder frame at 1x", clean: [4, 4, 4], fault: [4, 6, 4], frame: round, box: box(90, 24, radius: 12), scale: 1),
        // Not at a whole point, as after a layout that centres.
        Case(name: "at half a point", clean: [4.5, 4.5, 4.5], fault: [4.5, 6.5, 4.5]),
        Case(name: "at a quarter of a point", clean: [4.25, 4.25, 4.25], fault: [4.25, 6.25, 4.25]),
        // Known to be missed.
        Case(name: "a tile smaller than a box", clean: [4, 4, 4], fault: [4, 7, 4], box: box(12, 12, radius: 3, white: 0.3),
            missed: "Under 14 points are letters and ticks",
            unmeasured: "Under 14 points are letters and ticks"),
        Case(name: "one more at 1x", clean: [4, 4, 4], fault: [4, 5, 4], scale: 1,
            missed: "An edge is only known to the pixel"),
    ]

    /// Every box is measured, also in the picture without a fault, so a clean one is not only one that
    /// was not seen.
    @Test(arguments: cases)
    func theCleanPictureIsMeasuredAndHasNoMark(item: Case) throws {
        let readings = try read(item, item.clean)
        #expect(!readings.contains { reading in
            guard case .gap = reading.finding?.fault else { return false }
            return true
        })
        let box = item.shapes(item.clean)[1].rect
        withKnownIssue(Comment(rawValue: item.unmeasured ?? "")) {
            #expect(readings.contains { isSame($0.inner, box) }, "the box was not measured")
        } when: { item.unmeasured != nil }
    }

    @Test(arguments: cases)
    func theFaultIsMarked(item: Case) throws {
        let box = item.shapes(item.fault)[1].rect
        let marks = try read(item, item.fault).compactMap(\.finding).filter { finding in
            guard case .gap = finding.fault else { return false }
            return isSame(finding.inner, box)
        }
        withKnownIssue(Comment(rawValue: item.missed ?? "")) {
            #expect(marks.map(\.isCertain) == [item.isSure])
        } when: { item.missed != nil }
    }

    private func read(_ item: Case, _ gaps: [Double]) throws -> [Reading] {
        let image = try draw(item.shapes(gaps), scale: item.scale)
        return Checker(try #require(Bitmap(image, scale: item.scale))).readings()
    }

    private func isSame(_ a: CGRect, _ b: CGRect) -> Bool {
        [a.minX - b.minX, a.minY - b.minY, a.maxX - b.maxX, a.maxY - b.maxY].allSatisfy { abs($0) <= 1 }
    }
}
