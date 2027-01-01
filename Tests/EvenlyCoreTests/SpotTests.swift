import CoreGraphics
import Testing

@testable import EvenlyCore

struct SpotTests {
    private func spots(_ shapes: [Shape], scale: Double = 2) throws -> [Spot] {
        let checker = Checker(try #require(Bitmap(try draw(shapes, scale: scale), scale: scale)))
        return checker.spots(checker.readings())
    }

    private func gaps(_ spot: Spot) -> [Double] { Side.allCases.map { (spot.spaces[$0].gap * 2).rounded() / 2 } }

    private let bar = Shape(rect: CGRect(x: 40, y: 40, width: 260, height: 32), radius: 12, white: 0.9)
    private func chip(_ x: Double) -> Shape { Shape(rect: CGRect(x: x, y: 44, width: 60, height: 24), radius: 8, white: 0.6) }

    /// Top, bottom, left, right: to the box beside it, or to the frame.
    @Test(arguments: [1.0, 2.0])
    func aBoxTellsHowFarTheNextThingIs(scale: Double) throws {
        let all = try spots([bar, chip(44), chip(112), chip(183)], scale: scale)
        let chips = all.filter { $0.box.width < 100 }.sorted { $0.box.minX < $1.box.minX }
        #expect(chips.map(gaps) == [[4, 4, 4, 8], [4, 4, 8, 11], [4, 4, 11, 57]])
        #expect(gaps(try #require(all.first { $0.box.width > 200 })) == [40, 128, 40, 100])
    }

    /// The space to a taller or a shorter box is where the two are beside each other.
    @Test func aSpaceIsAsWideAsTheTwoAreBesideEachOther() throws {
        let all = try spots([
            Shape(rect: CGRect(x: 40, y: 40, width: 80, height: 100), radius: 8, white: 0.6),
            Shape(rect: CGRect(x: 140, y: 60, width: 80, height: 30), radius: 8, white: 0.6),
        ])
        let tall = try #require(all.first { $0.box.height > 90 })
        #expect(tall.spaces.right.rect == CGRect(x: 120, y: 60, width: 20, height: 30))
        #expect(tall.spaces.right.gap == 20)
    }

    /// What a person reads on the screen is what an agent reads in the list.
    @Test func aFaultHasTheSameGapsAsInTheList() throws {
        let card = Shape(rect: CGRect(x: 40, y: 40, width: 260, height: 36), radius: 12, white: 1, line: 0.8)
        let checker = Checker(try #require(Bitmap(try draw([card, chip(44)], scale: 2), scale: 2)))
        let readings = checker.readings(), finding = try #require(readings.compactMap(\.finding).first)
        let spot = try #require(checker.spots(readings).first { $0.box == finding.inner })
        for side in Side.allCases {
            if let gap = finding.gaps[side] { #expect(spot.spaces[side].gap == gap) }
        }
    }
}
