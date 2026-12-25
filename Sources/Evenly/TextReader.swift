import CoreGraphics
import Foundation
import Vision

/// The words in a picture of a window, read once for all the boxes in it.
nonisolated struct TextReader {
    private struct Line {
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

    /// Loads what the reading needs. The first time after an install that can take a minute.
    @concurrent
    static func warmUp() async {
        let space = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.none.rawValue), let blank = context.makeImage() else { return }
        _ = try? await request.perform(on: blank)
    }

    @concurrent
    init(_ shot: WindowShot) async {
        let found = (try? await Self.request.perform(on: shot.image)) ?? []
        lines = found.compactMap { line in
            guard let best = line.topCandidates(1).first, best.confidence >= 0.4 else { return nil }
            return Line(text: best.string, frame: line.boundingBox.toImageCoordinates(shot.frame.size, origin: .upperLeft))
        }
    }

    /// The words in a box; empty when there are none.
    func text(in box: CGRect) -> String {
        let text = lines.filter { box.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
            .map(\.text).joined(separator: " ")
        return text.count > 60 ? text.prefix(60) + "…" : text
    }

    /// The first words after a box in its frame, for a swatch or an icon with none of its own.
    func text(beside box: CGRect, in frame: CGRect) -> String {
        lines.filter { frame.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
            .min { distance(box, $0.frame) < distance(box, $1.frame) }?.text ?? ""
    }

    private func distance(_ box: CGRect, _ line: CGRect) -> Double {
        let across = max(line.minX - box.maxX, box.minX - line.maxX, 0), down = max(line.minY - box.maxY, box.minY - line.maxY, 0)
        // Of two lines side by side with the box, the upper one is the name.
        return across + down + max(line.minY - box.minY, 0) / 100
    }
}
