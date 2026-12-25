import CoreGraphics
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
        #expect(abs(inner - 4) <= 1.5 && abs(outer - 12) <= 1.5 && abs(wanted - 8) <= 1.5)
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

    @Test func theSelectedTextOfAFieldIsNotSure() throws {
        let box = chip(top: 8, bottom: 8, left: 10, radius: 0)
        func letter(at x: Double) -> Shape {
            Shape(rect: CGRect(x: x, y: box.rect.midY - 5, width: 2, height: 10), radius: 0, white: 0)
        }
        #expect(try check([field, box, letter(at: box.rect.minX + 1)]).allSatisfy { !$0.isCertain })
        #expect(try check([field, box, letter(at: box.rect.maxX - 3)]).allSatisfy { !$0.isCertain })
        // The words of a button are away from its edges, also when it has a line around it.
        #expect(try check([field, box, letter(at: box.rect.minX + 8)]).contains { $0.isCertain })
        var lined = box
        lined.line = 0.5
        #expect(try check([field, lined, letter(at: box.rect.minX + 8)]).contains { $0.isCertain })
    }

    @Test(arguments: [4.0, 5, 6])
    func aSquareBoxInARoundCornerIsSeen(left: Double) throws {
        let findings = try check([field, chip(top: 4, bottom: 8, left: left, radius: 0)])

        #expect(findings.first?.isCertain == true && findings.first?.gaps.left == left)
    }

    @Test func aLineAtTheFootOfAFrameMayBelongToIt() throws {
        // A picture with a line at its foot, 90 high with the line, and a badge of 34 in it.
        let page = Shape(rect: CGRect(x: 40, y: 40, width: 290, height: 53), radius: 0, white: 0.82)
        let picture = Shape(rect: CGRect(x: 40, y: 40, width: 290, height: 52), radius: 0, white: 0.9)
        func badge(top: Double) -> Shape {
            Shape(rect: CGRect(x: 160, y: 40 + top, width: 80, height: 34), radius: 6, white: 1)
        }
        // In the middle with the line, and in the middle without it.
        #expect(try check([page, picture, badge(top: 9.5)]).isEmpty)
        #expect(try check([page, picture, badge(top: 9)]).isEmpty)
        #expect(try check([page, picture, badge(top: 6)]).contains { $0.isCertain })
    }

    @Test func aSquareButtonOffTheMiddleIsNoSelectedText() throws {
        let button = chip(top: 4, bottom: 8, left: 5, radius: 0)
        let icon = Shape(rect: CGRect(x: button.rect.minX + 1, y: button.rect.minY + 6, width: 8, height: 12), radius: 0, white: 0)
        #expect(try check([field, button, icon]).contains { $0.isCertain })
    }

    @Test func aShadowUnderAFrameIsNoLine() throws {
        // Lighter with every half point down.
        let shadow = (1...6).reversed().map { step in
            let out = Double(step) / 2
            return Shape(rect: CGRect(x: 40, y: 40, width: 300, height: 44 + out), radius: 0, white: 0.70 + 0.045 * out * 2)
        }
        let card = Shape(rect: CGRect(x: 40, y: 40, width: 300, height: 44), radius: 0, white: 0.96)
        let button = Shape(rect: CGRect(x: 49, y: 49, width: 80, height: 27), radius: 6, white: 0.8)
        #expect(try check(shadow + [card, button]).contains { $0.isCertain })
    }

    @Test func aThickRuleIsNoLineOfTheFrame() throws {
        let rule = Shape(rect: CGRect(x: 40, y: 40, width: 300, height: 46), radius: 0, white: 0.6)
        let header = Shape(rect: CGRect(x: 40, y: 40, width: 300, height: 44), radius: 0, white: 0.93)
        let button = Shape(rect: CGRect(x: 51, y: 51, width: 80, height: 25), radius: 6, white: 0.75)
        #expect(try check([rule, header, button], scale: 1).contains { $0.isCertain })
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
}
