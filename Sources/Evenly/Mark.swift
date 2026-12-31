import CoreGraphics
import EvenlyCore

/// One box that was measured in one window.
nonisolated struct Seen: Sendable {
    let window: CGWindowID
    let reading: Reading
    /// The words in the box, or beside it, to find it by in the code.
    var text = ""

    mutating func read(_ reader: TextReader) {
        if let next = reading.next {
            text = [reading.inner, next].map(reader.text(in:)).filter { !$0.isEmpty }.joined(separator: ", ")
            return
        }
        text = reader.text(in: reading.inner)
        if text.isEmpty {
            let near = reader.text(beside: reading.inner, in: reading.outer)
            if !near.isEmpty { text = "beside “\(near)”" }
        }
    }
}

/// One finding in one window.
nonisolated struct Mark: Sendable {
    let window: CGWindowID
    let finding: Finding
    let text: String
    /// Whether the last scan of the app did not have it.
    var isNew = false
    /// Whether it is on the list of what is meant.
    var isIgnored = false
}
