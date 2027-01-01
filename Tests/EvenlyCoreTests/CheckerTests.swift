import CoreGraphics
import Testing

@testable import EvenlyCore

/// Pictures with a known answer: boxes drawn at two pixels for each point.
struct CheckerTests {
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
        #expect(abs(inner - 4) <= 0.5 && abs(outer - 12) <= 0.5 && abs(wanted - 8) <= 0.5)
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

    @Test(arguments: [1.0, 2.0], [6.0, 9, 14, 20])
    func aRadiusIsReadAsItWasDrawn(scale: Double, radius: Double) throws {
        let frame = Shape(rect: CGRect(x: 40, y: 40, width: 240, height: 60), radius: radius, white: 0.9)
        let box = Shape(rect: CGRect(x: 44, y: 44, width: 120, height: 52), radius: radius, white: 0.7)
        let finding = try #require(try check([frame, box], scale: scale).first)
        guard case .corner(let inner, let outer, _) = finding.fault else { Issue.record("not a corner"); return }
        #expect(abs(inner - radius) <= 0.75 && abs(outer - radius) <= 0.75)
    }

    /// Where a curve covers a pixel in part, a frame of nearly the colour of the page takes another share.
    @Test(arguments: [1.0, 2.0], [247.0, 250])
    func theRadiusOfAFaintFrameIsReadToAPoint(scale: Double, level: Double) throws {
        let frame = Shape(rect: CGRect(x: 40, y: 40, width: 240, height: 60), radius: 8, white: level / 255)
        let box = Shape(rect: CGRect(x: 44, y: 44, width: 120, height: 52), radius: 8, white: 0.7)
        let finding = try #require(try check([frame, box], scale: scale).first)
        guard case .corner(_, let outer, _) = finding.fault else { Issue.record("not a corner"); return }
        #expect(abs(outer - 8) <= 1)
    }

    /// A shadow next to a card is no line around it, so it is not a part of the card.
    @Test(arguments: [1.0, 2.0], [nil, 0.6])
    func aShadowIsNoPartOfItsCard(scale: Double, line: Double?) throws {
        for radius in [8.0, 12] {
            var card = Shape(rect: CGRect(x: 40, y: 40, width: 240, height: 36), radius: radius, white: 1, line: line, shadow: 0.3)
            let button = Shape(rect: CGRect(x: 44, y: 44, width: 60, height: 24), radius: 5, white: 0.8)
            let finding = try #require(try check([card, button], scale: scale).first { $0.isCertain })
            for (gap, drawn) in [(finding.gaps.top, 4.0), (finding.gaps.bottom, 8), (finding.gaps.left, 4)] {
                #expect(abs(try #require(gap) - drawn) <= 0.25)
            }
            card.rect.size.height = 32
            #expect(try check([card, button], scale: scale).allSatisfy { !$0.isCertain })
        }
    }

    /// The small shadow of a card on the web is as dark as the line of the card, so that no edge is between
    /// them. Its rim looks like a frame around the card.
    @Test(arguments: [1.0, 2.0], [0.2, 0.45])
    func aSmallShadowNextToALineIsNoPartOfTheCard(scale: Double, shadow: Double) throws {
        for (line, radius) in [(0.9, 8.0), (0.9, 12), (nil, 8), (nil, 12)] as [(Double?, Double)] {
            var card = Shape(rect: CGRect(x: 40, y: 40, width: 120, height: 36), radius: radius, white: 1, line: line, shadow: shadow, blur: 4)
            let button = Shape(rect: CGRect(x: 44, y: 44, width: 44, height: 24), radius: 5, white: 0.8)
            let finding = try #require(try check([card, button], scale: scale).first { $0.inner.width < 50 })
            for (gap, drawn) in [(finding.gaps.top, 4.0), (finding.gaps.bottom, 8), (finding.gaps.left, 4)] where finding.isCertain {
                #expect(abs(try #require(gap) - drawn) <= 0.25)
            }
            #expect(finding.isCertain || scale == 1)
            card.rect.size.height = 32
            #expect(try check([card, button], scale: scale).allSatisfy { !$0.isCertain })
        }
    }

    /// A faint shadow ends in the same few colours on each side, as a line around the card would.
    @Test(arguments: [1.0, 2.0], [4.0, 6])
    func theEndOfAFaintShadowIsNoFrame(scale: Double, blur: Double) throws {
        for radius in [6.0, 10, 12] {
            let card = Shape(rect: CGRect(x: 40, y: 40, width: 94, height: 32), radius: radius, white: 1, shadow: 0.1, blur: blur)
            let button = Shape(rect: CGRect(x: 44, y: 44, width: 44, height: 24), radius: 4, white: 0.8)
            #expect(try check([card, button], scale: scale).allSatisfy { !$0.isCertain })
        }
    }

    /// Turned into another space, colours that were the same may come out a level apart.
    @Test func theColoursOfTheDisplayAreKept() throws {
        let space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let context = try #require(CGContext(
            data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let pink = try #require(CGColor(colorSpace: space, components: [1, 0.2, 0.4, 1]))
        context.setFillColor(pink)
        context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        let image = try #require(context.makeImage())
        let bitmap = try #require(Bitmap(image, scale: 1))
        #expect(bitmap[0, 0] & 0xffffff == 0x6633ff)
    }

    /// Where the shadow has the colour of the card, nobody sees where the card ends.
    @Test(arguments: [1.0, 2.0])
    func anEdgeLostInItsShadowIsNotSure(scale: Double) throws {
        for radius in [8.0, 12] {
            let card = Shape(rect: CGRect(x: 40, y: 40, width: 240, height: 32), radius: radius, white: 0.93, shadow: 0.3)
            let button = Shape(rect: CGRect(x: 44, y: 44, width: 60, height: 24), radius: 5, white: 0.8)
            #expect(try check([card, button], scale: scale).allSatisfy { !$0.isCertain })
        }
    }

    /// The button covers a part of the curve, where the frame was once lost.
    @Test(arguments: [1.0, 2.0], [nil, 0.75])
    func aButtonCloseToTheCurveOfItsFrameIsMeasured(scale: Double, line: Double?) throws {
        for radius in [12.0, 16] {
            let frame = Shape(rect: CGRect(x: 40, y: 40, width: 240, height: 36), radius: radius, white: line == nil ? 0.93 : 0.97, line: line)
            let button = Shape(rect: CGRect(x: 44, y: 44, width: 60, height: 24), radius: 8, white: 0.82)
            #expect(try check([frame, button], scale: scale).contains { $0.isCertain })
        }
    }

    @Test(arguments: [1.0, 2.0])
    func aCapsuleHasNoCornersToFollow(scale: Double) throws {
        for height in [24.0, 32, 44] {
            let card = Shape(rect: CGRect(x: 40, y: 40, width: 240, height: height + 8), radius: 12, white: 0.95)
            let capsule = Shape(rect: CGRect(x: 44, y: 44, width: 120, height: height), radius: height / 2, white: 0)
            #expect(try check([card, capsule], scale: scale).isEmpty)
        }
    }

    /// The divider starts at the text and ends at the side of the card, over its middle.
    @Test(arguments: [1.0, 2.0])
    func aDividerDoesNotHideItsCard(scale: Double) throws {
        let card = Shape(rect: CGRect(x: 40, y: 40, width: 240, height: 88), radius: 10, white: 0.93)
        let divider = Shape(rect: CGRect(x: 56, y: 83.5, width: 224, height: 1), radius: 0, white: 1)
        let button = Shape(rect: CGRect(x: 44, y: 46, width: 80, height: 30), radius: 6, white: 0.7)
        #expect(try !check([card, divider, button], scale: scale).isEmpty)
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
