import SwiftUI

struct IssueList: View {
    let model: ScanModel
    let scan: Scan
    let mostRows: Double

    @Namespace private var hover
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(model.issues) { issue in
                    IssueRow(issue: issue, isNew: issue.isNew && model.changes != nil, isHovered: model.hovered == issue.id, hover: hover,
                        copy: { Report(model: model, scan: scan, issues: [issue]).copy() },
                        reason: Binding { model.reason(of: issue) } set: { model.explain(issue, $0) },
                        ignoreOrRestore: model.canIgnore ? { ignoreOrRestore(issue) } : nil,
                        reach: model.hovered == issue.id ? model.reach(of: issue) : issue.marks.count)
                    .onHover { isInside in
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                            if isInside {
                                model.hovered = issue.id
                            } else if model.hovered == issue.id {
                                model.hovered = nil
                            }
                        }
                    }
                }
            }
        }
        .scrollIndicators(.automatic)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(Double(model.issues.count), mostRows) * Metrics.rowHeight)
        .clipShape(.rect(cornerRadius: Metrics.innerRadius))
    }

    private func ignoreOrRestore(_ issue: Issue) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { model.ignoreOrRestore(issue) }
    }
}
