import CoreGraphics
import EvenlyCore

/// One finding in one window.
nonisolated struct Mark: Sendable {
    let window: CGWindowID
    let finding: Finding
    /// The words in the box, or beside it, to find it by in the code.
    var text = ""

    mutating func read(_ reader: TextReader) {
        text = reader.text(in: finding.inner)
        if text.isEmpty {
            let near = reader.text(beside: finding.inner, in: finding.outer)
            if !near.isEmpty { text = "beside “\(near)”" }
        }
    }
}
