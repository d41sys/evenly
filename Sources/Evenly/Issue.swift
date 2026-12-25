import CoreGraphics
import EvenlyCore
import SwiftUI

/// The same fault wherever it was found: rows of one list are one mistake in the code.
nonisolated struct Issue: Identifiable, Sendable {
    /// The number it has in the list and on the screen.
    let id: Int
    private(set) var marks: [Mark]

    var finding: Finding { marks[0].finding }
    var isNew: Bool { marks[0].isNew }
    var isIgnored: Bool { marks[0].isIgnored }
    var entries: [ScanFile.Entry] { marks.map { ScanFile.Entry($0.finding, text: $0.text) } }

    /// Of its number and its marks: red when it is sure, grey when it is ignored.
    var color: Color { isIgnored ? .gray : finding.isCertain ? .red : .orange }

    /// The words in or beside its first box that has some.
    var text: String? { marks.lazy.map(\.text).first { !$0.isEmpty } }

    var title: String {
        text.map { $0.prefix(1).uppercased() + $0.dropFirst() }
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

    private func isSame(as mark: Mark) -> Bool {
        isNew == mark.isNew && finding.measured == mark.finding.measured && finding.advice == mark.finding.advice
            && abs(finding.inner.height - mark.finding.inner.height) < 1
    }
}
