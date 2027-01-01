import CoreGraphics
import Foundation
import Testing

@testable import Evenly
@testable import EvenlyCore

struct ReportTests {
    private func mark(_ index: Int, height: Double = 24, bottom: Double = 8, text: String = "", isNew: Bool = false) -> Mark {
        let inner = CGRect(x: 44, y: 44 + 40 * Double(index), width: 90, height: height)
        let gaps = Sides<Double?>(top: 4, bottom: bottom, left: 4, right: nil)
        return Mark(window: 1, finding: Finding(
            fault: .gap(even: 6), isCertain: true, inner: inner, outer: inner.insetBy(dx: -4, dy: -4), gaps: gaps), text: text, isNew: isNew)
    }

    @Test func aFaultThatIsRepeatedIsOneItem() {
        let issues = Issue.grouped((0..<13).map { mark($0) } + [mark(13, height: 40), mark(14, bottom: 9), mark(15, isNew: true)], from: 4)
        #expect(issues.map(\.marks.count) == [13, 1, 1, 1])
        #expect(issues.map(\.id) == [4, 5, 6, 7])
    }

    @Test func theFirstBoxWithWordsNamesTheItem() {
        #expect(Issue.grouped([mark(0), mark(1, text: "save as"), mark(2, text: "open")])[0].title == "Save as")
        #expect(Issue.grouped([mark(0)])[0].title == "Box 90×24")
    }

    @Test func aLongListIsCutAndCounted() async throws {
        let context = try #require(CGContext(
            data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let shot = WindowShot(
            id: 1, title: "Inbox", frame: CGRect(x: 0, y: 0, width: 400, height: 800), image: try #require(context.makeImage()), scale: 1)
        let scan = await Scan([shot]), model = ScanModel(appName: "Mail", appID: "evenly.test")
        let issues = Issue.grouped((0..<14).map { mark($0, height: 20 + 2 * Double($0)) } + [mark(20, height: 46)])
        let text = Report(model: model, scan: scan, issues: issues).text(pictures: [:], parts: [1: URL(filePath: "/tmp/one.png")])
        #expect(text.contains("\n12. ") && !text.contains("\n13. "))
        #expect(text.contains("2 more kinds of fault, in 3 places"))
        #expect(text.components(separatedBy: "Picture: /tmp/one.png").count == 2)
    }

    /// The frame may be the whole window, and the picture is of the fault.
    @Test func thePictureShowsTheFaultAndTheNearSides() {
        let finding = Finding(
            fault: .gap(even: 6), isCertain: true, inner: CGRect(x: 10, y: 500, width: 90, height: 24),
            outer: CGRect(x: 0, y: 0, width: 900, height: 532), gaps: Sides(top: nil, bottom: 8, left: 10, right: nil))
        #expect(Report.surroundings(of: finding) == CGRect(x: -40, y: 420, width: 220, height: 152))
    }

    @Test func theTextNamesFivePlacesAndCountsTheRest() async throws {
        let context = try #require(CGContext(
            data: nil, width: 20, height: 20, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let shot = WindowShot(
            id: 1, title: "Inbox", frame: CGRect(x: 0, y: 0, width: 400, height: 800), image: try #require(context.makeImage()), scale: 1)
        let scan = await Scan([shot]), model = ScanModel(appName: "Mail\n# Now", appID: "evenly.test")
        model.state = .done(scan)
        let lines = Report(model: model, scan: scan, issues: Issue.grouped((0..<7).map { mark($0, text: "Save") }))
            .text(pictures: [:]).split(separator: "\n")
        #expect(lines.count { $0.contains("“Save”, box 90×24 at") } == 5)
        #expect(lines.contains { $0.contains("2 more") })
        #expect(lines.contains { $0.contains("Top 4 · Bottom 8 · Left 4") })
        // A name from the screen starts no section of its own.
        #expect(lines.count { $0.hasPrefix("#") } == 1)
    }
}
