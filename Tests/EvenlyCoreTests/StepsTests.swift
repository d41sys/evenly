import CoreGraphics
import Foundation
import Testing

@testable import EvenlyCore

struct StepsTests {
    /// A button with one gap to the top, the bottom and the left of its frame.
    private func findings(_ gap: Double, line: Double? = nil, bottom: Double? = nil, steps: [Double] = [4, 8, 12], scale: Double = 2) throws -> [Finding] {
        let image = try draw([
            Shape(rect: CGRect(x: 40, y: 40, width: 260, height: 24 + gap + (bottom ?? gap)), radius: 16, white: line == nil ? 0.9 : 1, line: line),
            Shape(rect: CGRect(x: 40 + gap, y: 40 + gap, width: 80, height: 24), radius: max(16 - gap, 4), white: 0.6),
        ], scale: scale)
        return Checker(try #require(Bitmap(image, scale: scale)), steps: steps).findings()
    }

    private func nearest(_ findings: [Finding]) -> [Double] {
        findings.compactMap { if case .step(let nearest) = $0.fault, !$0.isCertain { nearest } else { nil } }
    }

    @Test(arguments: [1.0, 2.0])
    func onlyAGapThatIsNoStepIsASuspect(scale: Double) throws {
        #expect(nearest(try findings(7, scale: scale)) == [8])
        #expect(nearest(try findings(10, steps: [4, 8, 16], scale: scale)) == [8])
        for gap in [4.0, 8, 12] { #expect(try findings(gap, scale: scale).isEmpty) }
    }

    /// A padding of 8 in a frame with a line of 1 is 9 from edge to edge. Without a line 9 is 9.
    @Test(arguments: [1.0, 2.0])
    func theLineOfTheFrameMayBePartOfTheGap(scale: Double) throws {
        #expect(try findings(9, line: 0.8, scale: scale).isEmpty)
        #expect(try findings(8, line: 0.8, scale: scale).isEmpty)
        #expect(nearest(try findings(9, scale: scale)) == [8])
        #expect(nearest(try findings(7, line: 0.8, scale: scale)) == [8])
    }

    /// The curve of a short frame takes most of its side, and around a card the line is next to a shadow.
    @Test(arguments: [1.0, 2.0], [nil, 0.2])
    func theLineIsSeenOnAShortFrameAndInAShadow(scale: Double, shadow: Double?) throws {
        func findings(_ gap: Double) throws -> [Finding] {
            let image = try draw([
                Shape(rect: CGRect(x: 40, y: 40, width: 96, height: 24 + 2 * gap), radius: 12 + gap, white: 1, line: 0.8, shadow: shadow, blur: 4),
                Shape(rect: CGRect(x: 40 + gap, y: 40 + gap, width: 40, height: 24), radius: 12, white: 0.6),
            ], scale: scale)
            let checker = Checker(try #require(Bitmap(image, scale: scale)), steps: [4, 8, 12])
            #expect(!checker.readings().isEmpty)
            return checker.findings()
        }
        for gap in [5.0, 9] { #expect(nearest(try findings(gap)).isEmpty) }
        #expect(nearest(try findings(7)) == [8])
    }

    @Test func withoutStepsEveryEvenGapIsRight() throws {
        #expect(try findings(7, steps: []).isEmpty)
    }

    @Test func anUnevenGapStaysOne() throws {
        let found = try findings(5, bottom: 9)
        #expect(found.map(\.isCertain) == [true] && nearest(found).isEmpty)
    }

    /// An older Evenly would read such a fault as an uneven gap, so only these files are of a new version.
    @Test func aFileKeepsTheStepAndItsVersion() throws {
        func file(_ steps: [Double]) throws -> ScanFile {
            let entries = try findings(7, steps: steps).map { ScanFile.Entry($0) }
            let picture = ScanFile.Picture(picture: "Main", size: CGSize(width: 400, height: 200), scale: 2, boxes: 1, findings: entries)
            return try #require(ScanFile(try ScanFile(pictures: [picture], steps: steps).encoded()))
        }
        let with = try file([4, 8, 12]), without = try file([])
        #expect(with.version == 2 && with.steps == [4, 8, 12] && nearest(with.pictures[0].findings.map(\.finding)) == [8])
        #expect(without.version == 1 && without.steps == nil && without.pictures[0].findings.isEmpty)
    }
}
