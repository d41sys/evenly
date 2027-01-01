import CoreGraphics
import Testing

@testable import EvenlyCore

struct ComparisonTests {
    /// A box in a field, at (40, 40) unless it is moved.
    private func box(
        _ gaps: Sides<Double?>, x: Double = 44, y: Double = 44, width: Double = 70, text: String = ""
    ) -> (reading: Reading, text: String) {
        let inner = CGRect(x: x, y: y, width: width, height: 24)
        let outer = CGRect(x: x - (gaps.left ?? 0), y: y - (gaps.top ?? 0), width: 240, height: 36)
        let near = Side.allCases.compactMap { gaps[$0] }
        let isEven = near.max()! - near.min()! < 0.75
        let finding = Finding(fault: .gap(even: 6), isCertain: true, inner: inner, outer: outer, gaps: gaps)
        return (Reading(inner: inner, outer: outer, gaps: gaps, finding: isEven ? nil : finding), text)
    }

    private let size = CGSize(width: 400, height: 500)
    private let uneven = Sides<Double?>(top: 4, bottom: 8, left: 4, right: nil)
    private let even = Sides<Double?>(top: 6, bottom: 6, left: 6, right: nil)

    private func compare(
        _ before: [(reading: Reading, text: String)], _ now: [(reading: Reading, text: String)],
        names: (String, String) = ("Main", "Main"), scale: Double = 2
    ) -> Comparison {
        let entries = before.compactMap { item in item.reading.finding.map { ScanFile.Entry($0, text: item.text) } }
        return Comparison(
            earlier: ScanFile(pictures: [.init(picture: names.0, size: size, scale: 2, boxes: 3, findings: entries)]),
            now: [.init(picture: names.1, size: size, scale: scale, boxes: now)])
    }

    @Test func aBoxThatIsEvenNowIsFixed() {
        let result = compare([box(uneven, text: "Save")], [box(even, x: 46, y: 46, text: "Save")])
        #expect(result.past.map(\.fate) == [.fixed] && result.new.isEmpty)
    }

    @Test func anEvenGapIsFixedOnceItIsAStep() {
        func box(_ gap: Double, _ fault: Finding.Fault?) -> (reading: Reading, text: String) {
            let inner = CGRect(x: 40 + gap, y: 40 + gap, width: 70, height: 24), outer = CGRect(x: 40, y: 40, width: 240, height: 24 + 2 * gap)
            let gaps = Sides<Double?>(top: gap, bottom: gap, left: gap, right: nil)
            return (Reading(inner: inner, outer: outer, gaps: gaps, finding: fault.map {
                Finding(fault: $0, isCertain: false, inner: inner, outer: outer, gaps: gaps)
            }), "Save")
        }
        let off = box(7, .step(nearest: 8))
        #expect(compare([off], [box(8, nil)]).past.map(\.fate) == [.fixed])
        #expect(compare([off], [box(6, .step(nearest: 4))]).past.map(\.fate) == [.stillThere])
        // A corner is told first, and then nobody looked at the step.
        let corner = box(7, .corner(inner: 2, outer: 12, wanted: 5))
        #expect(compare([off], [corner]).past.map(\.fate) == [.notSeen])
        #expect(compare([corner], [off]).new.isEmpty)
        // The same gap is not fixed because nothing is said of it.
        #expect(compare([off], [box(7, nil)]).past.map(\.fate) == [.notSeen])
        // An uneven gap was made even, and is no step.
        #expect(compare([self.box(Sides(top: 4, bottom: 10, left: 7, right: nil), x: 47, y: 47, text: "Save")], [off]).new.count == 1)
    }

    @Test func aBoxThatIsUnevenInAnotherWayIsStillThere() {
        let other = Sides<Double?>(top: 5, bottom: 7, left: 5, right: nil)
        let result = compare([box(uneven)], [box(other, x: 45, y: 45)])
        #expect(result.past.map(\.fate) == [.stillThere] && result.new.isEmpty)
    }

    @Test func aBoxFarDownThePageIsKnownByItsWords() {
        #expect(compare([box(uneven, text: "Save")], [box(even, y: 400, text: "Save")]).past.map(\.fate) == [.fixed])
        #expect(compare([box(uneven)], [box(even, y: 400)]).past.map(\.fate) == [.notSeen])
    }

    @Test func aFaultThatWasNotThereIsNew() {
        let result = compare([box(uneven, text: "Save")], [box(even, text: "Save"), box(uneven, y: 200, text: "Open")])
        #expect(result.past.map(\.fate) == [.fixed] && result.new == [.init(window: 0, box: 1)])
    }

    /// The same control with other words in the same place is another page.
    @Test func theCrossOfATagIsReadInMoreThanOneWay() {
        for (was, now) in [("Product ×", "Product X"), ("Product", "Product x")] {
            #expect(compare([box(uneven, text: was)], [box(even, text: now)]).past.map(\.fate) == [.fixed])
        }
        #expect(compare([box(uneven, text: "X")], [box(even, text: "Y")]).past.map(\.fate) == [.notSeen])
    }

    @Test func anotherPageIsNeverFixed() {
        #expect(compare([box(uneven, text: "Save")], [box(even, text: "Delete")]).past.map(\.fate) == [.notSeen])
        #expect(compare([box(uneven, text: "Save")], [box(even)]).past.map(\.fate) == [.notSeen])
        #expect(compare([box(uneven, text: "Save")], []).past.map(\.fate) == [.notSeen])
    }

    @Test func aSideThatIsNoLongerMeasuredProvesNothing() {
        let result = compare([box(uneven)], [box(Sides(top: 4, bottom: nil, left: 4, right: nil))])
        #expect(result.past.map(\.fate) == [.notSeen])
    }

    /// The corner was as wrong before, only the gaps hid it.
    @Test func theCornerOfAFixedBoxIsNotNew() {
        let seen = box(even, text: "Save").reading
        let corner = Finding(
            fault: .corner(inner: 10, outer: 13, wanted: 7), isCertain: false, inner: seen.inner, outer: seen.outer, gaps: seen.gaps)
        let now = Reading(inner: seen.inner, outer: seen.outer, gaps: seen.gaps, finding: corner)
        let result = compare([box(uneven, text: "Save")], [(now, "Save")])
        #expect(result.past.map(\.fate) == [.fixed] && result.new.isEmpty)
    }

    @Test func aRowIsFixedOnlyWhenItsGapsAgree() {
        func space(_ gap: Double, isOdd: Bool) -> (reading: Reading, text: String) {
            let inner = CGRect(x: 40, y: 40, width: 60, height: 24), outer = CGRect(x: 0, y: 0, width: 600, height: 400)
            let next = CGRect(x: 100 + gap, y: 40, width: 60, height: 24)
            let none = Sides<Double?>(top: nil, bottom: nil, left: nil, right: nil)
            let odd = Finding(fault: .spacing(gap: gap, others: 8), isCertain: false, inner: inner, outer: outer, gaps: none, next: next)
            return (Reading(inner: inner, outer: outer, gaps: none, next: next, finding: isOdd ? odd : nil), "A, B")
        }
        let before = [space(11, isOdd: true)]
        #expect(compare(before, [space(8, isOdd: false)]).past.map(\.fate) == [.fixed])
        #expect(compare(before, [space(10, isOdd: true)]).past.map(\.fate) == [.stillThere])
        // The box alone, even in its frame, says nothing about the gap after it.
        #expect(compare(before, [box(even, x: 40, y: 40, width: 60, text: "A, B")]).past.map(\.fate) == [.notSeen])
    }

    @Test func aScreenWithFewerPixelsProvesNothing() {
        #expect(compare([box(uneven, text: "Save")], [box(even, text: "Save")], scale: 1).past.map(\.fate) == [.notSeen])
        #expect(compare([box(uneven, text: "Save")], [box(uneven, text: "Save")], scale: 1).past.map(\.fate) == [.stillThere])
    }

    @Test func ofTwoEqualBoxesOnlyTheOneThatWasFixedIs() {
        let before = [box(uneven), box(uneven, y: 100)]
        #expect(compare(before, [box(uneven), box(even, y: 100)]).past.map(\.fate) == [.stillThere, .fixed])
        #expect(compare(before, [box(even), box(uneven, y: 100)]).past.map(\.fate) == [.fixed, .stillThere])
        #expect(compare(before, [box(uneven)]).past.map(\.fate) == [.stillThere, .notSeen])
    }

    /// A list that scrolled: either row may be the one that was uneven.
    @Test func boxesThatFitAlikeAreNotGuessed() {
        let before = [box(uneven, y: 300, text: "Edit")]
        let now = [box(even, y: 100, text: "Edit"), box(uneven, y: 150, text: "Edit")]
        #expect(compare(before, now).past.map(\.fate) == [.notSeen])
    }

    @Test func aWindowIsKnownByItsNameOrByBeingTheOnlyOne() {
        #expect(compare([box(uneven)], [box(even)], names: ("Draft", "Draft, edited")).past.map(\.fate) == [.fixed])
        let entry = ScanFile.Entry(box(uneven).reading.finding!)
        let result = Comparison(
            earlier: ScanFile(pictures: [.init(picture: "before/a.png", size: size, scale: 2, boxes: 3, findings: [entry])]),
            now: [.init(picture: "after/b.png", size: size, scale: 2, boxes: [box(uneven)]), .init(picture: "after/a.png", size: size, scale: 2, boxes: [box(even)])])
        #expect(result.past.map(\.now) == [.init(window: 1, box: 0)])
    }

    private func compare(
        _ before: [[(reading: Reading, text: String)]], now: [[(reading: Reading, text: String)]]
    ) -> Comparison {
        Comparison(
            earlier: ScanFile(pictures: before.map { boxes in
                .init(picture: "Untitled", size: size, scale: 2, boxes: 3, findings: boxes.compactMap { item in
                    item.reading.finding.map { ScanFile.Entry($0, text: item.text) }
                })
            }),
            now: now.map { .init(picture: "Untitled", size: size, scale: 2, boxes: $0) })
    }

    @Test func windowsOfOneNameAreToldApartByTheirBoxes() {
        let popup = [box(even, text: "Menu")], main = [box(uneven, text: "Save")]
        // The popup closed, and the two changed places.
        #expect(compare([popup, main], now: [main]).past.map(\.now) == [.init(window: 0, box: 0)])
        #expect(compare([popup, main], now: [main, popup]).new.isEmpty)
        // Two windows of the same page, one of them even: which of them it was is not known.
        let fixed = [box(even, text: "Save")]
        #expect(compare([main, fixed], now: [fixed, main]).past.map(\.fate) == [.notSeen])
    }

    @Test func aFaultWithoutSidesProvesNothing() {
        var entry = ScanFile.Entry(box(uneven).reading.finding!)
        entry.gaps = ["Top": 4]
        let result = Comparison(
            earlier: ScanFile(pictures: [.init(picture: "a", size: size, scale: 2, boxes: 3, findings: [entry])]),
            now: [.init(picture: "a", size: size, scale: 2, boxes: [box(even)])])
        #expect(result.past.map(\.fate) == [.notSeen])
    }
}
