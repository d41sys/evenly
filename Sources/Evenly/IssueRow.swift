import SwiftUI

/// One fault. A press copies only this one.
struct IssueRow: View {
    let issue: Issue
    let isNew: Bool
    let isHovered: Bool
    let hover: Namespace.ID
    let copy: () -> Void

    @State private var isCopied = false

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
                    .background(issue.finding.isCertain ? .red : .orange, in: .capsule)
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
            .padding(.horizontal, Metrics.gap)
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
        .onChange(of: isHovered) { if !isHovered { isCopied = false } }
    }
}
