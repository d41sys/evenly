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

    @Test func theReasonStaysWithTheFault() throws {
        var file = IgnoreFile()
        file.ignore([entry(text: "Save"), entry(text: "Open")], of: "app", window: "Main")
        file.explain([entry(text: "Save")], of: "app", " A control of the system ")
        #expect(IgnoreFile(try file.encoded())?.apps["app"]?.map(\.reason) == ["A control of the system", nil])
        file.ignore([entry(text: "Save")], of: "app")
        #expect(file.apps["app"]?.map(\.reason) == ["A control of the system", nil])
        file.explain([entry(text: "Save")], of: "app", "")
        #expect(file.apps["app"]?.map(\.reason) == [nil, nil])
    }

    /// Only a box that is in the window, by its words, can say that its entry is not needed.
    @Test func anEntryIsOutdatedOnlyWhereItsBoxIsSeen() {
        func window(_ title: String, _ text: String, _ finding: Finding?) -> Comparison.Window {
            let box = finding ?? self.finding(Sides(top: 6, bottom: 6, left: 6, right: nil))
            let reading = Reading(inner: box.inner, outer: box.outer, gaps: box.gaps, finding: finding)
            return Comparison.Window(picture: title, size: CGSize(width: 400, height: 200), scale: 2, boxes: [(reading, text)])
        }
        let known = finding(Sides(top: 4, bottom: 8, left: 4, right: nil))
        let ignored = Ignored(entry(text: "Save"), window: "Main")
        #expect(ignored.isOutdated(in: window("Main", "Save", nil)))
        #expect(!ignored.isOutdated(in: window("Main", "Save", known)))
        #expect(!ignored.isOutdated(in: window("Main", "Open", nil)))
        #expect(!ignored.isOutdated(in: window("Other", "Save", nil)))
        #expect(!Ignored(entry(), window: "Main").isOutdated(in: window("Main", "", nil)))
    }

    @Test(arguments: ["", "{}", #"{"version":2,"apps":{}}"#, #"{"version":1,"apps":{"a":[{"width":70,"height":24,"measured":{}}]}}"#])
    func aBrokenFileIsRefused(text: String) {
        #expect(IgnoreFile(Data(text.utf8)) == nil)
    }
}
