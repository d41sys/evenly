import CoreGraphics
import Foundation
import Testing

@testable import EvenlyCore

/// Pages of one window, whose boxes are 90 by 24 points in a field of 300 points.
struct AcceptedFileTests {
    private struct Row {
        var text: String, top = 6.0, bottom = 6.0, x = 40.0, isCertain = true
    }

    private func window(_ rows: [Row], from y: Double = 40) -> Comparison.Window {
        Comparison.Window(picture: "Main", size: CGSize(width: 400, height: 600), scale: 2, boxes: rows.enumerated().map { index, row in
            let outer = CGRect(x: row.x, y: y + 60 * Double(index), width: 300, height: 24 + row.top + row.bottom)
            let inner = CGRect(x: outer.minX + 6, y: outer.minY + row.top, width: 90, height: 24)
            let gaps = Sides<Double?>(top: row.top, bottom: row.bottom, left: 6, right: nil)
            let finding = row.top == row.bottom ? nil
                : Finding(fault: .gap(even: 6), isCertain: row.isCertain, inner: inner, outer: outer, gaps: gaps)
            return (Reading(inner: inner, outer: outer, gaps: gaps, finding: finding), row.text)
        })
    }

    private func accept(_ window: Comparison.Window, into file: inout AcceptedFile) {
        file.accept(ScanFile.Picture(
            picture: window.picture, size: window.size, scale: window.scale, boxes: window.boxes.count,
            findings: window.boxes.compactMap { box in box.reading.finding.map { ScanFile.Entry($0, text: box.text) } }), window)
    }

    private let first = [Row(text: "Save", top: 4, bottom: 8), Row(text: "Open"), Row(text: "Print")]
    private let second = [Row(text: "Delete"), Row(text: "Rename", top: 3, bottom: 9)]

    @Test func eachPageIsKnownByItself() throws {
        var file = AcceptedFile()
        accept(window(first), into: &file)
        #expect(file.new(in: window(first)) == [])
        #expect(file.new(in: window(second)) == nil)
        accept(window(second), into: &file)
        #expect(file.pages.count == 2)
        #expect(file.new(in: window(first)) == [] && file.new(in: window(second)) == [])
        let read = try #require(AcceptedFile(try file.encoded()))
        #expect(read.new(in: window(second + [Row(text: "Move", top: 4, bottom: 8)])) == [2])
        // Again on the same page: in its place, not beside it.
        accept(window(first), into: &file)
        #expect(file.pages.count == 2)
    }

    @Test func aFixIsNotNew() {
        var file = AcceptedFile()
        accept(window(first), into: &file)
        #expect(file.new(in: window([Row(text: "Save"), first[1], first[2]])) == [])
    }

    @Test func aFaultThatGotWorseIsNew() {
        var file = AcceptedFile()
        accept(window([Row(text: "Save", top: 4, bottom: 8), Row(text: "Open", top: 5, bottom: 7, isCertain: false)]), into: &file)
        #expect(file.new(in: window([Row(text: "Save", top: 2, bottom: 10), Row(text: "Open", top: 5, bottom: 7, isCertain: false)])) == [0])
        #expect(file.new(in: window([Row(text: "Save", top: 4, bottom: 8), Row(text: "Open", top: 5, bottom: 7)])) == [1])
    }

    /// Every page has the same sidebar, and that does not make them one page.
    @Test func whatAllPagesShareIsNotEnough() {
        let sidebar = (0..<12).map { Row(text: "Item \($0)", x: 0) }
        var file = AcceptedFile()
        accept(window(sidebar + first), into: &file)
        #expect(file.new(in: window(sidebar + second + [Row(text: "Share"), Row(text: "Lock", top: 4, bottom: 8)])) == nil)
    }

    @Test(arguments: [14, 40])
    func aLargeSidebarIsNotEnoughEither(count: Int) {
        let sidebar = (0..<count).map { Row(text: "Item \($0)", x: 0) }
        let other = second + [Row(text: "Lock", top: 4, bottom: 8)]
        var file = AcceptedFile()
        accept(window(sidebar + first), into: &file)
        #expect(file.new(in: window(sidebar + other)) == nil)
        accept(window(sidebar + other), into: &file)
        #expect(file.new(in: window(sidebar + first)) == [] && file.new(in: window(sidebar + other)) == [])
    }

    @Test(arguments: ["", "5ave"])
    func wordsThatWereNotReadMakeNoFaultNew(text: String) {
        var file = AcceptedFile()
        let rest = first.dropFirst() + [Row(text: "Cut"), Row(text: "Copy")]
        accept(window(first + rest), into: &file)
        #expect(file.new(in: window([Row(text: text, top: 4, bottom: 8)] + first.dropFirst() + rest)) == [])
    }

    /// A line above moves boxes without words, so which is which is not known.
    @Test func boxesThatLookAlikeKeepTheirFaults() {
        let rows = [Row(text: "", top: 4, bottom: 8), Row(text: ""), Row(text: "", top: 4, bottom: 8)]
        var file = AcceptedFile()
        accept(window(rows), into: &file)
        #expect(file.new(in: window(rows, from: 52)) == [])
    }

    @Test(arguments: ["", "{}", #"{"version":2,"pages":[]}"#])
    func aBrokenFileIsRefused(text: String) {
        #expect(AcceptedFile(Data(text.utf8)) == nil)
    }
}
