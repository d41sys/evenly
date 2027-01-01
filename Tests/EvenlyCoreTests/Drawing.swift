import CoreGraphics
import Testing

@testable import EvenlyCore

/// A rounded rectangle to draw in a test, in points, with the shade of its line when it has one.
struct Shape {
    var rect: CGRect, radius: Double, white: Double
    var line: Double?
    /// How dark the shadow around it is, from 0 to 1.
    var shadow: Double?
    /// How far that shadow goes, in points.
    var blur = 10.0
}

/// Checks a white picture of 400 by 200 points with these shapes on it.
func check(_ shapes: [Shape], scale: Double = 2) throws -> [Finding] {
    Checker.check(try draw(shapes, scale: scale), scale: scale)
}

func draw(_ shapes: [Shape], scale: Double) throws -> CGImage {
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
        if let shadow = shape.shadow {
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: -shape.blur / 5 * scale), blur: shape.blur * scale, color: CGColor(gray: 0, alpha: shadow))
            fill(shape.rect, shape.radius, shape.line ?? shape.white)
            context.restoreGState()
        }
        if let line = shape.line {
            fill(shape.rect, shape.radius, line)
            fill(shape.rect.insetBy(dx: 1, dy: 1), max(shape.radius - 1, 0), shape.white)
        } else {
            fill(shape.rect, shape.radius, shape.white)
        }
    }
    return try #require(context.makeImage())
}
