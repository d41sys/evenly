import CoreGraphics
import Foundation

/// What was found, in the form other programs read. Lengths are in points and not rounded.
public struct ScanFile: Codable, Sendable {
    /// Goes up when an older reader would misunderstand the file.
    public static let version = 1

    public struct Picture: Codable, Sendable {
        public var picture: String
        public var findings: [Entry]

        public init(picture: String, findings: [Finding]) {
            self.picture = picture
            self.findings = findings.map(Entry.init)
        }
    }

    public struct Entry: Codable, Sendable {
        public struct Place: Codable, Sendable {
            var x: Double, y: Double, width: Double, height: Double

            init(_ rect: CGRect) {
                (x, y, width, height) = (rect.minX, rect.minY, rect.width, rect.height)
            }

            public var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
        }

        public struct Corner: Codable, Sendable {
            var inner: Double, outer: Double, wanted: Double
        }

        public var isCertain: Bool
        public var inner: Place, outer: Place
        /// The sides the box is near.
        public var gaps: [String: Double]
        /// The gap every side should have, for a fault in the gaps.
        public var evenGap: Double?
        /// The radii, for a fault in a corner.
        public var corner: Corner?

        public init(_ finding: Finding) {
            isCertain = finding.isCertain
            inner = Place(finding.inner)
            outer = Place(finding.outer)
            gaps = Dictionary(uniqueKeysWithValues: Side.allCases.compactMap { side in
                finding.gaps[side].map { (side.rawValue, $0) }
            })
            switch finding.fault {
            case .gap(let even): evenGap = even
            case .corner(let inner, let outer, let wanted):
                corner = Corner(inner: inner, outer: outer, wanted: wanted)
            }
        }
    }

    public var version = Self.version
    public var pictures: [Picture]

    public init(pictures: [Picture]) {
        self.pictures = pictures
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}
