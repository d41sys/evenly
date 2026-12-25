import CoreGraphics
import EvenlyCore
import Foundation
import Vision

/// The words in a picture of a window, read once for all the boxes in it.
nonisolated struct TextReader {
    struct Line {
        let text: String
        /// In points from the top left of the window.
        let frame: CGRect
    }

    private static var request: RecognizeTextRequest {
        var request = RecognizeTextRequest()
        request.recognitionLanguages = [Locale.Language(identifier: "vi-VN"), Locale.Language(identifier: "en-US")]
        request.usesLanguageCorrection = false
        return request
    }

    private let lines: [Line]

    init(lines: [Line]) { self.lines = lines }

    /// The system prepares its reader once for each new copy of a program. That takes a minute or
    /// more, and until it is done a request can fail.
    private static func read(_ image: CGImage) async throws -> [RecognizedTextObservation] {
        for _ in 0..<2 {
            if let found = try? await request.perform(on: image) { return found }
            try Task.checkCancellation()
        }
        return try await request.perform(on: image)
    }

    /// Whether words come at once. Until then a list that waits for them would stay empty for minutes.
    @MainActor private(set) static var isReady = false

    /// Prepares the reader before the first window is looked at.
    @concurrent
    static func warmUp() async {
        let space = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.none.rawValue), let blank = context.makeImage() else { return }
        guard (try? await read(blank)) != nil else { return }
        await MainActor.run { isReady = true }
    }

    @concurrent
    init(_ shot: WindowShot) async throws {
        lines = try await Self.read(shot.image).compactMap { line in
            guard let best = line.topCandidates(1).first, best.confidence >= 0.4 else { return nil }
            return Line(text: best.string, frame: line.boundingBox.toImageCoordinates(shot.frame.size, origin: .upperLeft))
        }
    }

    /// The words in a box; empty when there are none.
    func text(in box: CGRect) -> String {
        lines.filter { box.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
            .map(\.text).joined(separator: " ").asLabel
    }

    /// The first words after a box in its frame, for a swatch or an icon with none of its own.
    func text(beside box: CGRect, in frame: CGRect) -> String {
        lines.filter { frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
            .min { distance(box, $0.frame) < distance(box, $1.frame) }?.text.asLabel ?? ""
    }

    private func distance(_ box: CGRect, _ line: CGRect) -> Double {
        let across = max(line.minX - box.maxX, box.minX - line.maxX, 0), down = max(line.minY - box.maxY, box.minY - line.maxY, 0)
        // Of two lines side by side with the box, the upper one is the name.
        return across + down + max(line.minY - box.minY, 0) / 100
    }
}
