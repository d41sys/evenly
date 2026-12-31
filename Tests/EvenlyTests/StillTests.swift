import CoreGraphics
import Testing

@testable import Evenly

struct StillTests {
    private func scan(top: Double, width: Double = 90, id: CGWindowID = 1) async throws -> Scan {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: 600, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for (rect, white) in [(CGRect(x: 0, y: 0, width: 600, height: 200), 1.0), (CGRect(x: 40, y: 60, width: 480, height: 72), 0.9),
            (CGRect(x: 52, y: 84 - 2 * top, width: 2 * width, height: 48), 0.7)] {
            context.setFillColor(red: white, green: white, blue: white, alpha: 1)
            context.fill(rect)
        }
        let image = try #require(context.makeImage())
        return await Scan([WindowShot(id: id, title: "", frame: CGRect(x: 0, y: 0, width: 300, height: 100), image: image, scale: 2)])
    }

    /// While a box moves from 4 to 6, two scans never measure the same.
    @Test func aMovingBoxIsNotStill() async throws {
        let now = try await scan(top: 5)
        #expect(now.boxCount == 1)
        #expect(try await now.measures(sameAs: scan(top: 5)))
        #expect(try await !now.measures(sameAs: scan(top: 5.5)))
        #expect(try await !now.measures(sameAs: scan(top: 5, id: 2)))
    }

    @Test func aBarThatGrowsDoesNotMoveItsGaps() async throws {
        #expect(try await scan(top: 5).measures(sameAs: scan(top: 5, width: 92)))
    }
}
