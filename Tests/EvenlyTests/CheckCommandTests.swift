import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import Evenly

struct CheckCommandTests {
    /// A Retina screenshot of a button in a field, or of the field alone.
    private func picture(top: Double? = 6, dots: (Double, Double)? = (144, 144)) throws -> String {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: 800, height: 200, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        func fill(_ rect: CGRect, _ radius: Double, _ white: Double) {
            context.setFillColor(red: white, green: white, blue: white, alpha: 1)
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
        }
        fill(CGRect(x: 0, y: 0, width: 800, height: 200), 0, 1)
        fill(CGRect(x: 80, y: 60, width: 600, height: 72), 24, 0.9)
        if let top { fill(CGRect(x: 92, y: 84 - 2 * top, width: 180, height: 48), 12, 0.7) }
        let file = URL.temporaryDirectory.appending(path: "evenly-test-\(UUID().uuidString).png")
        let target = try #require(CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil))
        let size = dots.map { [kCGImagePropertyDPIWidth: $0.0, kCGImagePropertyDPIHeight: $0.1] as CFDictionary }
        CGImageDestinationAddImage(target, try #require(context.makeImage()), size)
        #expect(CGImageDestinationFinalize(target))
        return file.path(percentEncoded: false)
    }

    private func run(_ arguments: [String]) async -> Int32 { await CheckCommand(arguments).run() }

    /// The picture is clean, so an option that is let through ends with 0.
    @Test(arguments: [
        ["--al"], ["--scale", "0"], ["--scale=nan"], ["--scale="], ["--against", "--json"], ["--all=1"], ["--app", "a"],
        ["--against", "/nowhere/a.json"], ["--ignore", "/nowhere/a.json"], ["/nowhere/a.png"],
    ])
    func aWrongCommandEndsWithTwo(arguments: [String]) async throws {
        let clean = try picture()
        defer { try? FileManager.default.removeItem(atPath: clean) }
        #expect(await run(arguments + [clean]) == 2)
    }

    @Test func whatIsMeasuredDecidesTheEnd() async throws {
        let clean = try picture(), uneven = try picture(top: 4), empty = try picture(top: nil)
        defer { for file in [clean, uneven, empty] { try? FileManager.default.removeItem(atPath: file) } }
        #expect(await run([clean]) == 0)
        #expect(await run(["--scale=2", "--all", "--", clean]) == 0)
        #expect(await run([clean, uneven]) == 1)
        #expect(await run([empty]) == 2)
        #expect(await run([clean, empty]) == 2)
        #expect(await run([]) == 2)
        #expect(await run(["--scale"]) == 2)
        #expect(await run(["--help"]) == 0)
    }

    /// The numbers that programs write when they do not know.
    @Test(arguments: [nil, (72, 72), (96, 96), (300, 300), (144, 72)] as [(Double, Double)?])
    func aScaleIsNotGuessed(dots: (Double, Double)?) async throws {
        let file = try picture(dots: dots)
        defer { try? FileManager.default.removeItem(atPath: file) }
        #expect(await run([file]) == 2)
        #expect(await run(["--scale", "2", file]) == 0)
    }
}
