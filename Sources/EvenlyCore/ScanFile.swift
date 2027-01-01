import CoreGraphics
import Foundation

/// What was found, in the form other programs read. Lengths are in points and not rounded.
public struct ScanFile: Codable, Sendable {
    /// Goes up when an older reader would misunderstand the file. Only one with steps needs the newest.
    public static let version = 2

    public struct Picture: Codable, Sendable {
        public var picture: String
        /// The size of the picture in points.
        public var width: Double, height: Double
        /// Pixels per point.
        public var scale: Double
        /// How many boxes were measured. With none, no finding does not mean that the gaps are even.
        public var boxes: Int
        public var findings: [Entry]

        public init(picture: String, size: CGSize, scale: Double, boxes: Int, findings: [Entry]) {
            self.picture = picture
            (width, height) = (size.width, size.height)
            self.scale = scale
            self.boxes = boxes
            self.findings = findings
        }
    }

    public struct Entry: Codable, Sendable {
        public struct Place: Codable, Sendable {
            var x: Double, y: Double, width: Double, height: Double

            public init(_ rect: CGRect) {
                (x, y, width, height) = (rect.minX, rect.minY, rect.width, rect.height)
            }

            public var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
        }

        public struct Corner: Codable, Sendable {
            var inner: Double, outer: Double, wanted: Double
        }

        public struct Spacing: Codable, Sendable {
            var gap: Double, others: Double
            /// The box on the other side of the gap.
            var next: Place
        }

        public var isCertain: Bool
        public var inner: Place, outer: Place
        /// The sides the box is near.
        public var gaps: [String: Double]
        /// The gap every side should have, for a fault in the gaps.
        public var evenGap: Double?
        /// The radii, for a fault in a corner.
        public var corner: Corner?
        /// The gap to the next box of a row or a column, for one that is not like the others.
        public var spacing: Spacing?
        /// The step of the project that is the nearest to the gap, for an even gap that is none of them.
        public var nearestStep: Double?
        /// The words in the box or beside it.
        public var text: String?
        /// Whether it is on the list of what is meant.
        public var isIgnored: Bool?

        public var finding: Finding {
            let fault: Finding.Fault = if let corner {
                .corner(inner: corner.inner, outer: corner.outer, wanted: corner.wanted)
            } else if let spacing {
                .spacing(gap: spacing.gap, others: spacing.others)
            } else if let nearestStep {
                .step(nearest: nearestStep)
            } else {
                .gap(even: evenGap ?? 0)
            }
            return Finding(
                fault: fault, isCertain: isCertain, inner: inner.rect, outer: outer.rect,
                gaps: Sides(top: gaps["top"], bottom: gaps["bottom"], left: gaps["left"], right: gaps["right"]),
                next: spacing?.next.rect)
        }

        public init(_ finding: Finding, text: String = "") {
            self.text = text.isEmpty ? nil : text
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
            case .spacing(let gap, let others):
                spacing = Spacing(gap: gap, others: others, next: Place(finding.next ?? .null))
            case .step(let nearest): nearestStep = nearest
            }
        }
    }

    public var version: Int
    public var pictures: [Picture]
    /// The gaps that the project says it uses, when it was checked for them.
    public var steps: [Double]?

    public init(pictures: [Picture], steps: [Double] = []) {
        self.pictures = pictures
        self.steps = steps.isEmpty ? nil : steps
        version = steps.isEmpty ? 1 : Self.version
    }

    /// The scan in a file; nil when this version cannot read it, or when it has lengths no screen has.
    public init?(_ data: Data) {
        guard let file = try? JSONDecoder().decode(ScanFile.self, from: data), (1...Self.version).contains(file.version),
            file.pictures.allSatisfy(\.isPossible) else { return nil }
        self = file
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

private extension ScanFile.Picture {
    var isPossible: Bool {
        let lengths = [width, height, scale] + findings.flatMap { entry in
            let places = [entry.inner, entry.outer] + (entry.spacing.map { [$0.next] } ?? [])
            return places.flatMap { [$0.x, $0.y, $0.width, $0.height] } + entry.gaps.values
                + [entry.evenGap, entry.corner?.inner, entry.corner?.outer, entry.corner?.wanted, entry.spacing?.gap, entry.spacing?.others, entry.nearestStep]
                .compactMap { $0 }
        }
        return lengths.allSatisfy { abs($0) < 100_000 }
    }
}
