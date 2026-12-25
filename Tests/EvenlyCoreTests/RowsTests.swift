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

    @Test(arguments: [[8, 8, 8], [8, 8.5, 8], [8, 8, 24], [8, 11, 8, 11], [8, 11, 14], [8, 11]] as [[Double]])
    func thisIsNoSlip(gaps: [Double]) throws {
        #expect(spacing(try check(row(gaps))).isEmpty)
    }

    /// The bar takes room of its own, so the gap around it is no gap of the row.
    @Test func somethingBetweenTwoBoxesEndsTheRow() throws {
        let bar = Shape(rect: CGRect(x: 121, y: 60, width: 1, height: 24), radius: 0, white: 0.5)
        #expect(spacing(try check(row([8, 11, 8]) + [bar])).isEmpty)
    }

    @Test func onePixelForEachPointIsLessSure() throws {
        #expect(spacing(try check(row([8, 9, 8]), scale: 1)).isEmpty)
        #expect(spacing(try check(row([8, 11, 8]), scale: 1)).count == 1)
    }
}
