import CoreGraphics
import Testing

@testable import EvenlyCore

struct RowsTests {
    /// Boxes of 40 by 24 with these gaps between them, in a row or turned to a column.
    private func row(_ gaps: [Double], isRow: Bool = true, line: Double? = nil, widths: [Double] = []) -> [Shape] {
        var at = 20.0
        return (0...gaps.count).map { index in
            let width = index < widths.count ? widths[index] : isRow ? 40 : 18
            let rect = isRow ? CGRect(x: at, y: 60, width: width, height: 24) : CGRect(x: 60, y: at, width: 60, height: width)
            at += width + (index < gaps.count ? gaps[index] : 0)
            return Shape(rect: rect, radius: 6, white: 0.8, line: line)
        }
    }

    private func spacing(_ findings: [Finding]) -> [(gap: Double, others: Double)] {
        findings.compactMap { if case .spacing(let gap, let others) = $0.fault { (gap, others) } else { nil } }
    }

    @Test(arguments: [true, false], [nil, 0.5])
    func theGapThatIsNotLikeTheOthersIsSuspected(isRow: Bool, line: Double?) throws {
        let findings = try check(row([8, 11, 8], isRow: isRow, line: line))
        #expect(findings.count == 1 && findings.allSatisfy { !$0.isCertain })
        let found = try #require(spacing(findings).first)
        #expect(abs(found.gap - 11) <= 0.25 && abs(found.others - 8) <= 0.25)
        let first = isRow ? findings[0].inner.minX : findings[0].inner.minY
        #expect(abs(first - (isRow ? 68 : 46)) <= 0.5)
    }

    @Test func boxesOfOtherWidthsAreStillARow() throws {
        #expect(spacing(try check(row([8, 8, 10], widths: [40, 60, 30, 52]))).count == 1)
    }

    @Test func theDetailsUnderARowOfAListAreNotPartOfIt() throws {
        #expect(spacing(try check(row([8, 5, 8, 8], isRow: false, widths: [18, 18, 40, 18]))).isEmpty)
    }

    @Test(arguments: [[8, 8, 8], [8, 8.5, 8], [8, 8, 24], [8, 11, 8, 11], [8, 11, 14], [8, 11], [12, 4, 12], [16, 8, 16]] as [[Double]])
    func thisIsNoSlip(gaps: [Double]) throws {
        #expect(spacing(try check(row(gaps))).isEmpty)
    }

    /// The bar takes room of its own, so the gap around it is no gap of the row.
    @Test func somethingBetweenTwoBoxesEndsTheRow() throws {
        let bar = Shape(rect: CGRect(x: 121, y: 60, width: 1, height: 24), radius: 0, white: 0.5)
        #expect(spacing(try check(row([8, 11, 8]) + [bar])).isEmpty)
    }

    @Test(arguments: [1.0, 2.0])
    func aShortHeadingBetweenTheRowsOfAListEndsTheColumn(scale: Double) throws {
        var at = 10.0
        let rows = [16.0, 30, 16, 0].map { gap in
            defer { at += 28 + gap }
            return Shape(rect: CGRect(x: 10, y: at, width: 360, height: 28), radius: 6, white: 0.8)
        }
        let heading = Shape(rect: CGRect(x: 24, y: rows[1].rect.maxY + 10, width: 36, height: 10), radius: 0, white: 0.2)
        #expect(spacing(try check(rows, scale: scale)).count == 1)
        #expect(spacing(try check(rows + [heading], scale: scale)).isEmpty)
    }

    @Test func aColumnOfAGridIsNotFixedByItsRow() throws {
        func grid(_ down: [Double]) throws -> [(reading: Reading, text: String)] {
            var y = 20.0
            let shapes = (0...3).flatMap { line in
                defer { y += 30 + (line < 3 ? down[line] : 0) }
                return (0...3).map { Shape(rect: CGRect(x: 20 + 38 * Double($0), y: y, width: 30, height: 30), radius: 6, white: 0.8) }
            }
            return Checker(try #require(Bitmap(try draw(shapes, scale: 2), scale: 2))).readings().map { ($0, "") }
        }
        let size = CGSize(width: 400, height: 200), before = try grid([8, 11, 8])
        let file = ScanFile(pictures: [.init(picture: "a", size: size, scale: 2, boxes: 16, findings: before.compactMap { box in
            box.reading.finding.map { ScanFile.Entry($0, text: "") }
        })])
        #expect(file.pictures[0].findings.count == 4)
        for (down, fate) in [([8, 11, 8], .stillThere), ([8, 11, 12], .notSeen), ([8, 8, 8], .fixed)] as [([Double], Comparison.Fate)] {
            let now = Comparison(earlier: file, now: [.init(picture: "a", size: size, scale: 2, boxes: try grid(down))])
            #expect(now.past.map(\.fate) == Array(repeating: fate, count: 4))
            #expect(now.new.isEmpty)
        }
    }

    @Test func onePixelForEachPointIsLessSure() throws {
        #expect(spacing(try check(row([8, 9, 8]), scale: 1)).isEmpty)
        #expect(spacing(try check(row([8, 11, 8]), scale: 1)).count == 1)
    }
}
