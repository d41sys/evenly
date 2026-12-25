import CoreGraphics
import Testing

@testable import Evenly

struct WindowListTests {
    private func window(_ id: CGWindowID, _ x: Double, _ y: Double, _ width: Double, _ height: Double, layer: Int = 0) -> WindowList.Entry {
        WindowList.Entry(id: id, frame: CGRect(x: x, y: y, width: width, height: height), layer: layer)
    }

    private func front(_ windows: WindowList.Entry...) -> [CGWindowID] { WindowList.front(of: windows).map(\.id) }

    @Test func onlyTheFrontOneOfTwoWindowsIsMeasured() {
        #expect(front(window(1, 0, 0, 800, 600), window(2, 40, 40, 800, 600)) == [1])
        #expect(front(window(1, 0, 0, 500, 600), window(2, 900, 0, 1200, 900)) == [1])
    }

    @Test func aMenuIsMeasuredWithTheWindowUnderIt() {
        #expect(front(window(1, 100, 50, 200, 300, layer: 101), window(2, 0, 0, 800, 600), window(3, 0, 0, 800, 600)) == [1, 2])
        // Also when it reaches out of its window, or is alone.
        #expect(front(window(1, 790, 50, 200, 300, layer: 101), window(2, 0, 0, 800, 600)) == [1, 2])
        #expect(front(window(1, 100, 50, 200, 300, layer: 101)) == [1])
    }

    @Test func aSheetIsMeasuredWithTheWindowUnderIt() {
        #expect(front(window(1, 200, 30, 400, 200), window(2, 0, 0, 800, 600)) == [1, 2])
    }

    @Test func whatIsTooSmallToBeAWindowIsLeftOut() {
        #expect(front(window(1, 0, 0, 1, 1), window(2, 0, 0, 800, 600)) == [2])
        #expect(front() == [])
    }
}
