import CoreGraphics
import Foundation
import Testing

@testable import EvenlyCore

struct IgnoreTests {
    private func entry(
        _ gaps: Sides<Double?> = Sides(top: 4, bottom: 8, left: 4, right: nil), width: Double = 70, x: Double = 44, text: String = ""
    ) -> ScanFile.Entry {
        ScanFile.Entry(finding(gaps, width: width, x: x), text: text)
    }

    private func finding(_ gaps: Sides<Double?>, width: Double = 70, x: Double = 44) -> Finding {
        Finding(
            fault: .gap(even: 6), isCertain: true, inner: CGRect(x: x, y: 44, width: width, height: 24),
            outer: CGRect(x: 40, y: 40, width: 240, height: 36), gaps: gaps)
    }

    @Test func theSameFaultIsIgnoredWhereverItIs() {
        let ignored = Ignored(entry(text: "Save"))
        #expect(ignored.fits(entry(x: 300, text: "save")))
        #expect(!ignored.fits(entry(text: "Open")) && !ignored.fits(entry()))
        #expect(!ignored.fits(entry(width: 90, text: "Save")))
    }

    @Test func anotherGapIsMarkedAgain() {
        let ignored = Ignored(entry(text: "Save"))
        #expect(ignored.fits(entry(Sides(top: 4.5, bottom: 8, left: 4, right: nil), text: "Save")))
        #expect(!ignored.fits(entry(Sides(top: 5, bottom: 8, left: 4, right: nil), text: "Save")))
        #expect(!ignored.fits(entry(Sides(top: 4, bottom: 8, left: nil, right: nil), text: "Save")))
        #expect(!ignored.fits(entry(Sides(top: 4, bottom: 8, left: 4, right: 4), text: "Save")))
    }

    /// The colours of a grid have a name beside them and the same fault.
    @Test func oneClickCoversAGridOfSwatches() {
        #expect(Ignored(entry(text: "beside “Blue”")).fits(entry(x: 300, text: "beside “Green”")))
    }

    @Test func restoreTakesAwayWhatIgnoreAdded() throws {
        var file = IgnoreFile()
        file.ignore([entry(text: "Save"), entry(text: "Open"), entry(x: 200, text: "Save")], of: "app")
        #expect(file.apps["app"]?.count == 2)
        #expect(IgnoreFile(try file.encoded()) == file)
        file.restore([entry(text: "Save")], of: "app")
        #expect(file.apps["app"]?.map(\.text) == ["Open"])
        file.restore([entry(text: "Open")], of: "app")
        #expect(file == IgnoreFile())
    }

    @Test(arguments: ["", "{}", #"{"version":2,"apps":{}}"#, #"{"version":1,"apps":{"a":[{"width":70,"height":24,"measured":{}}]}}"#])
    func aBrokenFileIsRefused(text: String) {
        #expect(IgnoreFile(Data(text.utf8)) == nil)
    }

    @Test func anIgnoredFaultIsNewOnlyWhenItsGapChanged() {
        let size = CGSize(width: 400, height: 200)
        var old = entry(text: "Save")
        old.isIgnored = true
        func compare(_ gaps: Sides<Double?>) -> Comparison {
            let now = finding(gaps)
            let reading = Reading(inner: now.inner, outer: now.outer, gaps: gaps, finding: now)
            return Comparison(
                earlier: ScanFile(pictures: [.init(picture: "a", size: size, scale: 2, boxes: 3, findings: [old])]),
                now: [.init(picture: "a", size: size, scale: 2, boxes: [(reading, "Save")])])
        }
        let same = compare(Sides(top: 4, bottom: 8, left: 4, right: nil))
        #expect(same.past.isEmpty && same.new.isEmpty)
        #expect(compare(Sides(top: 3, bottom: 9, left: 4, right: nil)).new.count == 1)
    }
}
