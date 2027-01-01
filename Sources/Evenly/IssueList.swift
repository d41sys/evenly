import SwiftUI

struct IssueList: View {
    let model: ScanModel
    let scan: Scan
    let mostRows: Double

    @Namespace private var hover
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { list in
            ScrollView { rows }
                // A mark on the screen may have its row out of sight.
                .onChange(of: model.hoveredOnScreen) { _, issue in
                    guard let issue else { return }
                    withAnimation(slide) { list.scrollTo(issue) }
                }
        }
        .scrollIndicators(.automatic)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(Double(model.issues.count), mostRows) * Metrics.rowHeight)
        .clipShape(.rect(cornerRadius: Metrics.innerRadius))
    }

    private var slide: Animation? { reduceMotion ? nil : .snappy(duration: 0.18) }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(model.issues) { issue in
                IssueRow(issue: issue, isNew: issue.isNew && model.changes != nil, isHovered: model.hovered == issue.id, hover: hover,
                    copy: { Report(model: model, scan: scan, issues: [issue]).copy() },
                    reason: Binding { model.reason(of: issue) } set: { model.explain(issue, $0) },
                    ignoreOrRestore: model.canIgnore ? { ignoreOrRestore(issue) } : nil,
                    reach: model.hovered == issue.id ? model.reach(of: issue) : issue.marks.count)
                .onHover { isInside in
                    withAnimation(slide) {
                        if isInside {
                            model.hoveredInList = issue.id
                        } else if model.hoveredInList == issue.id {
                            model.hoveredInList = nil
                        }
                    }
                }
            }
        }
        .animation(slide, value: model.hoveredOnScreen)
    }

    private func ignoreOrRestore(_ issue: Issue) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { model.ignoreOrRestore(issue) }
    }
}
