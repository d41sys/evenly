import SwiftUI

/// One fault. A press copies only this one; the button at its end ignores it or brings it back.
struct IssueRow: View {
    let issue: Issue
    let isNew: Bool
    let isHovered: Bool
    let hover: Namespace.ID
    let copy: () -> Void
    /// Nil when the list of what is meant cannot be written.
    let ignoreOrRestore: (() -> Void)?
    /// How many places that button changes.
    let reach: Int

    @State private var isCopied = false

    /// The button is as far from the end of the row as from its top and bottom.
    private static let inset = (Metrics.rowHeight - Metrics.iconButtonSize) / 2

    var body: some View {
        Button {
            copy()
            isCopied = true
        } label: {
            HStack(spacing: Metrics.gap) {
                Text(issue.id, format: .number)
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(minWidth: 18, minHeight: 18)
                    .background(issue.color, in: .capsule)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(issue.title).lineLimit(1)
                        if issue.marks.count > 1 {
                            Text("×\(issue.marks.count)").foregroundStyle(.secondary).monospacedDigit()
                        }
                        if isNew { Text("New").font(.caption.bold()) }
                    }
                    Text(issue.finding.measured).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .foregroundStyle(.secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .opacity(isHovered ? 1 : 0)
            }
            .padding(.leading, Metrics.gap)
            .padding(.trailing, ignoreOrRestore == nil ? Metrics.gap : Self.inset + Metrics.iconButtonSize + Metrics.gap)
            .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, maxHeight: Metrics.rowHeight)
            .background {
                if isHovered {
                    RoundedRectangle(cornerRadius: Metrics.innerRadius)
                        .fill(.quaternary)
                        .matchedGeometryEffect(id: "hover", in: hover)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help("\(issue.finding.advice). Click to copy only this one.")
        .overlay(alignment: .trailing) {
            if let ignoreOrRestore {
                Button(
                    issue.isIgnored ? "Restore" : "Ignore",
                    systemImage: issue.isIgnored ? "arrow.uturn.backward" : "eye.slash", action: ignoreOrRestore)
                    .buttonStyle(IconButtonStyle())
                    .help(help)
                    .opacity(isHovered || issue.isIgnored ? 1 : 0)
                    .padding(.trailing, Self.inset)
            }
        }
        .onChange(of: isHovered) { if !isHovered { isCopied = false } }
    }

    private var help: String {
        if issue.isIgnored { return reach == 1 ? "Mark this one again" : "Mark all \(reach) again" }
        return reach == 1 ? "Ignore this one, as it is meant" : "Ignore all \(reach), as they are meant"
    }
}
