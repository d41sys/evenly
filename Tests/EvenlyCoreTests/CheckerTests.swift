import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import EvenlyCore

/// Pictures with a known answer: boxes drawn at two pixels for each point.
struct CheckerTests {
    private struct Shape {
        var rect: CGRect, radius: Double, white: Double
        var line: Double?
    }

    private func check(_ shapes: [Shape], scale: Double = 2) throws -> [Finding] {
        let width = Int(400 * scale), height = Int(200 * scale)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.translateBy(x: 0, y: Double(height))
        context.scaleBy(x: scale, y: -scale)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        for shape in shapes {
            func fill(_ rect: CGRect, _ radius: Double, _ white: Double) {
                context.setFillColor(red: white, green: white, blue: white, alpha: 1)
                context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
                context.fillPath()
            }
            if let line = shape.line {
                fill(shape.rect, shape.radius, line)
                fill(shape.rect.insetBy(dx: 1, dy: 1), max(shape.radius - 1, 0), shape.white)
            } else {
                fill(shape.rect, shape.radius, shape.white)
            }
        }
        return Checker.check(try #require(context.makeImage()), scale: scale)
    }

    private let field = Shape(rect: CGRect(x: 40, y: 40, width: 240, height: 36), radius: 12, white: 0.97, line: 0.75)

    private func chip(top: Double, bottom: Double, left: Double, radius: Double = 8) -> Shape {
        let rect = CGRect(x: 40 + left, y: 40 + top, width: 70, height: 36 - top - bottom)
        return Shape(rect: rect, radius: radius, white: 0.85)
    }

    @Test func evenChipIsFine() throws {
        #expect(try check([field, chip(top: 4, bottom: 4, left: 4)]).isEmpty)
    }

    @Test func gapsAreMeasuredWithTheLineIncluded() throws {
        let finding = try #require(try check([field, chip(top: 4, bottom: 8, left: 4)]).first)
        #expect(finding.isCertain)
        #expect(finding.gaps.top == 4 && finding.gaps.bottom == 8 && finding.gaps.left == 4)
        #expect(finding.gaps.right == nil)
        guard case .gap(let even) = finding.fault else { Issue.record("not a gap"); return }
        #expect(even == 6)
    }

    @Test func aWiderSideIsFound() throws {
        let finding = try #require(try check([field, chip(top: 4, bottom: 4, left: 7)]).first)
        #expect(finding.isCertain && finding.gaps.left == 7)
    }

    @Test func onePointApartIsFoundAndHalfIsNot() throws {
        #expect(try check([field, chip(top: 5, bottom: 5, left: 6)]).count == 1)
        #expect(try check([field, chip(top: 5, bottom: 5, left: 5.5)]).isEmpty)
    }

    @Test func aChipFarFromTheSideIsNotNearIt() throws {
        #expect(try check([field, chip(top: 4, bottom: 4, left: 90)]).isEmpty)
    }

    @Test func somethingBetweenTheChipAndTheSideCounts() throws {
        let icon = Shape(rect: CGRect(x: 46, y: 46, width: 5, height: 24), radius: 0, white: 0.2)
        #expect(try check([field, icon, chip(top: 4, bottom: 4, left: 14)]).isEmpty)
    }

    @Test func aFrameFourLevelsFromThePageIsSeen() throws {
        let quiet = Shape(rect: field.rect, radius: 12, white: 0.984)
        #expect(try check([quiet, chip(top: 4, bottom: 8, left: 4)]).count == 1)
    }

    @Test func aCornerThatDoesNotFollowIsOnlySuspected() throws {
        let finding = try #require(try check([field, chip(top: 4, bottom: 4, left: 4, radius: 4)]).first)
        #expect(!finding.isCertain)
        guard case .corner(let inner, let outer, let wanted) = finding.fault else { Issue.record("not a corner"); return }
        #expect(abs(inner - 4) <= 1 && abs(outer - 12) <= 1 && abs(wanted - 8) <= 1)
    }

    @Test func aDotInARingIsADrawing() throws {
        let ring = Shape(rect: CGRect(x: 40, y: 40, width: 30, height: 30), radius: 15, white: 0.6)
        let dot = Shape(rect: CGRect(x: 44, y: 47, width: 18, height: 18), radius: 9, white: 0.9)
        #expect(try check([ring, dot]).isEmpty)
    }

    @Test func aLineIconInAButtonIsNotABox() throws {
        let button = Shape(rect: CGRect(x: 40, y: 40, width: 40, height: 36), radius: 10, white: 0.9)
        let icon = Shape(rect: CGRect(x: 48, y: 50, width: 20, height: 16), radius: 3, white: 0.9, line: 0.2)
        #expect(try check([button, icon]).isEmpty)
    }

    @Test func aBlankPictureHasNothing() throws {
        #expect(try check([]).isEmpty)
    }

    /// The system's switch in a form: moved down when its size is set to mini, centred by default. Its
    /// knob casts a shadow, and the card is only a little off the page.
    @Test(arguments: ["light", "dark"])
    func theMiniSwitchOfAForm(theme: String) throws {
        let findings = try picture("switch-\(theme)", scale: 2).filter(\.isCertain)
        #expect(findings.count == 1)
        let gaps = try #require(findings.first).gaps
        #expect(gaps.top?.rounded() == 12 && gaps.bottom?.rounded() == 10 && gaps.right?.rounded() == 10)
    }

    @Test func theSelectedTextOfAFieldIsNotSure() throws {
        #expect(try check([field, chip(top: 8, bottom: 8, left: 10, radius: 0)]).allSatisfy { !$0.isCertain })
        #expect(try check([field, chip(top: 8, bottom: 8, left: 10, radius: 4)]).contains { $0.isCertain })
        // A square box that sits too high is no selection.
        #expect(try check([field, chip(top: 4, bottom: 8, left: 8, radius: 0)]).contains { $0.isCertain })
    }

    @Test func aGradientHasNoBoxes() throws {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil, width: 400, height: 300, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        // From near black in the middle to grey, 2.7 levels for each pixel down and 1.8 across.
        for y in 0..<300 {
            for x in 0..<400 {
                let dx = Double(x - 200) * 1.8, dy = Double(y - 150) * 2.7
                let white = min(15 + (dx * dx + dy * dy).squareRoot(), 160) / 255
                context.setFillColor(red: white, green: white, blue: white, alpha: 1)
                context.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        #expect(Checker.check(try #require(context.makeImage()), scale: 2).isEmpty)
    }

    /// The tree select of Weft before and after commit 1de73254 made its gaps even.
    @Test(arguments: ["light", "dark"])
    func theTreeSelectOfWeft(theme: String) throws {
        #expect(try picture("tree-select-before-\(theme)").contains { $0.isCertain && $0.gaps.top == 4 && $0.gaps.bottom == 8 })
        #expect(try picture("tree-select-after-\(theme)").isEmpty)
    }

    private func picture(_ name: String, scale: Double = 1) throws -> [Finding] {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Pictures"))
        let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        return Checker.check(try #require(CGImageSourceCreateImageAtIndex(source, 0, nil)), scale: scale)
    }
}
