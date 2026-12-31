import CoreGraphics
import Foundation
import Testing

@testable import EvenlyCore

struct ScanFileTests {
    @Test func aFileReadBackIsTheSame() throws {
        let gap = Finding(
            fault: .gap(even: 6), isCertain: true, inner: CGRect(x: 4, y: 4.25, width: 70, height: 24),
            outer: CGRect(x: 0, y: 0, width: 240, height: 36), gaps: Sides(top: 4.25, bottom: 7.75, left: 4, right: nil))
        let corner = Finding(
            fault: .corner(inner: 4, outer: 12, wanted: 8), isCertain: false, inner: gap.inner, outer: gap.outer,
            gaps: Sides(top: 4, bottom: 4, left: 4, right: nil))
        let data = try ScanFile(pictures: [.init(picture: "a.png", size: CGSize(width: 400, height: 200), scale: 2, boxes: 3, findings: [.init(gap, text: "Save"), .init(corner)])]).encoded()
        let read = try #require(ScanFile(data))

        #expect(read.version == ScanFile.version && read.pictures.map(\.picture) == ["a.png"])
        let entries = read.pictures[0].findings
        #expect(entries.map(\.isCertain) == [true, false])
        #expect(entries[0].inner.rect == gap.inner && entries[0].outer.rect == gap.outer)
        #expect(entries[0].gaps == ["top": 4.25, "bottom": 7.75, "left": 4] && entries[0].evenGap == 6 && entries[0].text == "Save")
        #expect(entries[1].evenGap == nil && entries[1].corner?.wanted == 8)
    }

    @Test(arguments: ["{}", "[]", "", #"{"version":2,"pictures":[]}"#,
        #"{"version":1,"pictures":[{"picture":"a","width":1e300,"height":1,"scale":2,"findings":[]}]}"#])
    func aFileThatIsNoScanIsRefused(text: String) {
        #expect(ScanFile(Data(text.utf8)) == nil)
    }
}
