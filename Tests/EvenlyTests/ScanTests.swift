import CoreGraphics
import EvenlyCore
import Foundation
import Testing

@testable import Evenly

/// Two fields of 300 by 36 points with a button in each, and the words that a reader finds in them.
struct ScanTests {
    private static let words = TextReader(lines: [("Save", 60), ("Open", 120)].map { text, y in
        TextReader.Line(text: text, frame: CGRect(x: 60, y: y - 6, width: 30, height: 12))
    })

    private func scan(_ tops: (Double, Double), ignoring: [Ignored] = [], since earlier: ScanFile? = nil, named: Bool = true, steps: [Double] = []) async throws -> Scan {
        let size = CGSize(width: 400, height: 200)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: 800, height: 400, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: 0, y: 400)
        context.scaleBy(x: 2, y: -2)
        func fill(_ rect: CGRect, _ radius: Double, _ white: Double) {
            context.setFillColor(red: white, green: white, blue: white, alpha: 1)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
        }
        fill(CGRect(origin: .zero, size: size), 0, 1)
        for (y, top) in [(42.0, tops.0), (102, tops.1)] {
            fill(CGRect(x: 40, y: y, width: 300, height: 36), 12, 0.9)
            fill(CGRect(x: 46, y: y + top, width: 90, height: 24), 6, 0.7)
        }
        let shot = WindowShot(
            id: 1, title: "Main", frame: CGRect(origin: .zero, size: size), image: try #require(context.makeImage()), scale: 2)
        let scan = await Scan([shot], ignoring: ignoring, steps: steps)
        return named ? scan.named(by: [0: Self.words], since: earlier) : scan
    }

    /// The entries of a scan with only the first field uneven.
    private func save() async throws -> [Ignored] {
        try await scan((3, 6)).file.pictures[0].findings.map { Ignored($0) }
    }

    @Test func aFixIsProvenOnlyWhenAllIsEven() async throws {
        let before = try await scan((3, 3)).file
        #expect(before.pictures[0].findings.map(\.text) == ["Save", "Open"])
        func compare(_ tops: (Double, Double)) async throws -> (String, Bool) {
            let now = try await scan(tops, since: before)
            let comparison = try #require(now.comparison)
            return (comparison.counts(suspects: false, now), comparison.isProven(suspects: false, now))
        }
        #expect(try await compare((6, 6)) == ("2 fixed", true))
        #expect(try await compare((6, 3)) == ("1 fixed, 1 still there", false))
        #expect(try await compare((3, 3)) == ("2 still there", false))
    }

    /// The window is at (100, 50) now. Save is uneven and Open is even.
    @Test func thePointerFindsAMarkAndWithOptionAnyBox() async throws {
        let model = ScanModel(appName: "Main", appID: "evenly.test")
        model.state = .done(try await scan((3, 6)))
        model.frames = [1: CGRect(x: 100, y: 50, width: 400, height: 200)]
        let save = CGPoint(x: 160, y: 110), open = CGPoint(x: 160, y: 170)
        func gaps() -> [Double]? { model.asked.map { asked in [asked.spot.spaces.top, asked.spot.spaces.bottom, asked.spot.spaces.left].map(\.gap) } }

        model.point(at: save, isAsking: false)
        #expect(model.hovered == 1)
        model.point(at: open, isAsking: false)
        #expect(model.hovered == nil && model.asked == nil)
        model.point(at: open, isAsking: true)
        #expect(gaps() == [6, 6, 6])
        model.point(at: save, isAsking: true)
        #expect(gaps() == [3, 9, 6] && model.hovered == nil)
        // Over the list, and outside of the window.
        for place in [nil, CGPoint(x: 90, y: 110)] {
            model.point(at: save, isAsking: true)
            model.point(at: place, isAsking: true)
            #expect(model.asked == nil)
        }
        // A row that is gone is not left by the pointer.
        model.hoveredInList = 2
        model.state = .done(try await scan((3, 6)))
        #expect(model.hovered == nil)
        // A window that closed has no boxes to ask about.
        model.frames = [:]
        model.point(at: save, isAsking: true)
        #expect(model.asked == nil)
    }

    @Test func whatIsNewComesFirst() async throws {
        let now = try await scan((3, 3), since: try await scan((3, 6)).file)
        #expect(now.certain.map(\.title) == ["Open", "Save"])
        #expect(now.certain.map(\.isNew) == [true, false])
        #expect(now.comparison?.isProven(suspects: false, now) == false)
    }

    @Test func theHookKeepsAnAgentOnlyForWhatIsNew() async throws {
        func outcome(_ tops: (Double, Double), _ accepted: AcceptedFile?, ignoring: [Ignored] = []) async throws -> (blocked: String?, passed: String?) {
            let scan = try await scan(tops, ignoring: ignoring)
            switch HookCommand.judge(scan, accepted, "App") {
            case .block(let message, _): return (message, nil)
            case .pass(let message), .unmeasured(let message): return (nil, message)
            }
        }
        let all = try await outcome((3, 3), nil)
        #expect(all.blocked?.contains("2 uneven gaps") == true && all.blocked?.contains("“Save”") == true)
        #expect(try await outcome((6, 6), nil).passed?.contains("“Main” (2 boxes) in App: no uneven gaps.") == true)
        #expect(try await outcome((3, 6), nil, ignoring: try await save()).passed?.contains("1 gap is ignored") == true)

        let page = try await scan((3, 6))
        var accepted = AcceptedFile()
        accepted.accept(page.file.pictures[0], page.windows[0])
        #expect(try await outcome((3, 6), accepted).passed?.contains("no new uneven gaps") == true)
        let new = try await outcome((3, 3), accepted)
        #expect(new.blocked?.contains("1 new uneven gap.") == true)
        #expect(new.blocked?.contains("“Open”") == true && new.blocked?.contains("“Save”") == false)
        #expect(try await outcome((3, 3), AcceptedFile()).passed?.contains("never accepted, so 2 uneven gaps") == true)
    }

    /// The project says which gaps it uses. One that it does not use is told to the person and keeps no agent.
    @Test func aGapThatIsNoStepKeepsNoAgent() async throws {
        guard case .pass(let message) = HookCommand.judge(try await scan((6, 6), steps: [4, 8]), nil, "App") else {
            Issue.record("The agent was kept")
            return
        }
        #expect(message.contains("no uneven gaps. 2 even gaps are none of the steps of the project: Save (Top 6 · Bottom 6 · Left 6)."))
        guard case .pass(let right) = HookCommand.judge(try await scan((6, 6), steps: [6]), nil, "App") else { return }
        #expect(!right.contains("steps"))
    }

    @Test func anIgnoredGapIsCountedApart() async throws {
        let now = try await scan((3, 3), ignoring: try await save())
        #expect(now.certain.map(\.title) == ["Open"] && now.ignored.map(\.title) == ["Save"])
        #expect(try await scan((2, 6), ignoring: try await save()).ignored.isEmpty)
    }

    @Test func nothingIsIgnoredBeforeTheWordsAreRead() async throws {
        var nameless = try await save()
        nameless[0].text = nil
        #expect(try await scan((3, 6), ignoring: nameless, named: false).certain.count == 1)
    }

    @Test func aGapThatIsIgnoredNoMoreIsStillThere() async throws {
        let ignored = try await save()
        let before = try await scan((3, 6), ignoring: ignored).file
        let without = try await scan((3, 6), since: before)
        #expect(without.comparison?.isProven(suspects: false, without) == false)
        let with = try await scan((3, 6), ignoring: ignored, since: before)
        #expect(with.comparison?.isProven(suspects: false, with) == true)
    }
}
