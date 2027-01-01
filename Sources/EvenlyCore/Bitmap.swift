import CoreGraphics

/// The pixels of a picture, four bytes each (red, green, blue, unused), top row first.
public struct Bitmap: Sendable {
    public let width: Int
    public let height: Int
    /// Pixels per point: 2 on a Retina display.
    public let scale: Double
    let pixels: [UInt32]

    public init?(_ image: CGImage, scale: Double) {
        let width = image.width, height = image.height
        // The colours of a display, turned into those of another space, come out a level apart where they
        // were the same. That is enough to cut a flat area in two.
        let own = image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil }
        guard width > 0, height > 0, scale > 0, let space = own ?? CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var pixels = [UInt32](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: width * 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        self.width = width
        self.height = height
        self.scale = scale
        self.pixels = pixels
    }

    subscript(x: Int, y: Int) -> UInt32 { pixels[y * width + x] }
}

/// How far apart two colours are: the largest difference in one channel, 0 to 255.
@inline(__always)
func distance(_ a: UInt32, _ b: UInt32) -> Int {
    if a == b { return 0 }
    let red = abs(Int(a & 0xff) - Int(b & 0xff))
    let green = abs(Int(a >> 8 & 0xff) - Int(b >> 8 & 0xff))
    let blue = abs(Int(a >> 16 & 0xff) - Int(b >> 16 & 0xff))
    return max(red, green, blue)
}
