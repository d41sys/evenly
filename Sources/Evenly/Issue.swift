import CoreGraphics
import EvenlyCore

/// The same fault wherever it was found: rows of one list are one mistake in the code.
nonisolated struct Issue: Identifiable, Sendable {
    /// The number it has in the list and on the screen.
    let id: Int
    private(set) var marks: [Mark]

    var finding: Finding { marks[0].finding }

    var title: String {
        let text = marks.lazy.map(\.text).first { !$0.isEmpty }
        return text.map { $0.prefix(1).uppercased() + $0.dropFirst() }
            ?? "Box \(finding.inner.width.short)×\(finding.inner.height.short)"
    }

    static func grouped(_ marks: [Mark], from first: Int = 1) -> [Issue] {
        var issues: [Issue] = []
        for mark in marks {
            if let same = issues.firstIndex(where: { $0.isSame(as: mark) }) {
                issues[same].marks.append(mark)
            } else {
                issues.append(Issue(id: first + issues.count, marks: [mark]))
            }
        }
        return issues
    }

    mutating func read(_ readers: [CGWindowID: TextReader]) {
        for index in marks.indices {
            if let reader = readers[marks[index].window] { marks[index].read(reader) }
        }
    }

    private func isSame(as mark: Mark) -> Bool {
        finding.measured == mark.finding.measured && finding.advice == mark.finding.advice
            && abs(finding.inner.height - mark.finding.inner.height) < 1
    }
}
