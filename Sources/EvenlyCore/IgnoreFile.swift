import Foundation

/// A fault that is meant: the box it is in, by its size and its words, and the lengths it may have.
public struct Ignored: Codable, Hashable, Sendable {
    /// The size of the box, in points.
    public var width: Double, height: Double
    /// The words in the box. Without any, every box of this size and these gaps fits.
    public var text: String?
    /// What was measured: the gap on each side, the two radii, or the odd gap of a row and the others.
    public var measured: [String: Double]

    public init(_ entry: ScanFile.Entry) {
        (width, height) = (entry.inner.rect.width, entry.inner.rect.height)
        // Words beside a box name one swatch of a grid, and all of them have the same fault.
        text = entry.text.flatMap { $0.hasPrefix("beside ") ? nil : $0 }
        if let corner = entry.corner {
            measured = ["inner radius": corner.inner, "outer radius": corner.outer]
        } else if let spacing = entry.spacing {
            measured = ["gap": spacing.gap, "others": spacing.others]
        } else {
            measured = entry.gaps
        }
    }

    /// Whether a fault is this one, with every length the same to half a point.
    public func fits(_ entry: ScanFile.Entry) -> Bool {
        let other = Ignored(entry)
        guard abs(width - other.width) <= 1, abs(height - other.height) <= 1,
            measured.keys == other.measured.keys, Self.words(text) == Self.words(other.text) else { return false }
        return measured.allSatisfy { name, length in
            // A radius is read from a few pixels of a curve.
            abs(length - (other.measured[name] ?? .infinity)) <= (name.hasSuffix("radius") ? 1 : 0.5)
        }
    }

    private static func words(_ text: String?) -> String {
        (text ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
    }
}

/// The ignored faults of each app, by its bundle identifier, or its name when it has none.
public struct IgnoreFile: Codable, Equatable, Sendable {
    public static let version = 1

    public var version = Self.version
    public var apps: [String: [Ignored]] = [:]

    public init() {}

    /// Nil when this version cannot read the file.
    public init?(_ data: Data) {
        guard let file = try? JSONDecoder().decode(IgnoreFile.self, from: data), file.version == Self.version,
            // An entry with nothing measured would fit what nobody ignored.
            file.apps.values.joined().allSatisfy({ !$0.measured.isEmpty }) else { return nil }
        self = file
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public mutating func ignore(_ entries: [ScanFile.Entry], of app: String) {
        for entry in entries where !apps[app, default: []].contains(where: { $0.fits(entry) }) {
            apps[app, default: []].append(Ignored(entry))
        }
    }

    public mutating func restore(_ entries: [ScanFile.Entry], of app: String) {
        apps[app]?.removeAll { ignored in entries.contains { ignored.fits($0) } }
        if apps[app]?.isEmpty == true { apps[app] = nil }
    }
}
