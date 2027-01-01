import SwiftUI

struct ResultsView: View {
    static let width = 328.0
    /// Rows in sight before the list scrolls; the half shows that there are more.
    private static let mostRows = 6.5

    let model: ScanModel
    let onMeasure: () -> Void
    let onClose: () -> Void
    let onSize: (CGSize) -> Void

    var body: some View {
        VStack(spacing: Metrics.gap) {
            header
            switch model.state {
            case .scanning: message("Measuring…", detail: nil)
            case .needsPermission: permission
            case .failed(let reason): message("Could not capture the window", detail: reason)
            case .done(let scan): results(scan)
            }
        }
        .padding(Metrics.gap)
        .frame(width: Self.width)
        .background(.background, in: .rect(cornerRadius: Metrics.outerRadius))
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { onSize($0) }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: Metrics.gap) {
            VStack(alignment: .leading, spacing: 1) {
                Text(headline).font(.headline)
                Text(model.appName).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                if let changes = model.changes {
                    Text(changes).font(.callout).fixedSize(horizontal: false, vertical: true)
                        .help("Since the last time you measured this app")
                }
            }
            Spacer(minLength: 0)
            if model.isMeasured {
                Button("Measure Again", systemImage: "arrow.clockwise", action: onMeasure)
                    .buttonStyle(IconButtonStyle())
                    .disabled(!model.canMeasureAgain)
                    .help("Measure again and see what was fixed (⌃⌥L)")
            }
            Button("Close", systemImage: "xmark", action: onClose)
                .buttonStyle(IconButtonStyle())
                .help("Close (Esc)")
        }
        .padding(.leading, Metrics.gap)
    }

    private var headline: String {
        guard let scan = model.scan else { return "Evenly" }
        if model.isMeasuring { return "Measuring…" }
        if scan.boxCount == 0 { return "Nothing to measure" }
        let count = scan.certain.reduce(0) { $0 + $1.marks.count }
        return count == 0 ? "No uneven gaps" : "\(count) uneven \(count == 1 ? "gap" : "gaps")"
    }

    @ViewBuilder
    private func results(_ scan: Scan) -> some View {
        if !model.issues.isEmpty {
            IssueList(model: model, scan: scan, mostRows: Self.mostRows)
        } else {
            message(nil, detail: scan.boxCount == 0
                ? "No box close to the edge of another was found."
                : "Checked \(scan.boxCount) \(scan.boxCount == 1 ? "box" : "boxes").")
        }
        if let problem = model.ignoreProblem { message(nil, detail: problem) }
        if !scan.suspected.isEmpty || !scan.ignored.isEmpty {
            HStack(spacing: Metrics.gap) { more(scan) }
        }
        if !model.faults.isEmpty {
            CopyButton(title: "Copy for Agent") { Report(model: model, scan: scan, issues: model.faults).copy() }
        }
        if scan.hasBoxes { message(nil, detail: "Hold ⌥ and point at a box to see its gaps.").font(.callout) }
    }

    @ViewBuilder
    private func more(_ scan: Scan) -> some View {
        if !scan.suspected.isEmpty {
            Button(model.showsSuspects ? "Hide Suspects" : "Show \(scan.suspected.count) \(scan.suspected.count == 1 ? "Suspect" : "Suspects")") {
                model.showsSuspects.toggle()
            }
            .buttonStyle(QuietButtonStyle())
            .help("May be on purpose: wide gaps, lists that scroll, corners that do not share a centre")
        }
        if !scan.ignored.isEmpty {
            Button(model.showsIgnored ? "Hide Ignored" : "Show \(scan.ignored.reduce(0) { $0 + $1.marks.count }) Ignored") {
                model.showsIgnored.toggle()
            }
            .buttonStyle(QuietButtonStyle())
            .help("Gaps you said are meant. Each can be restored.")
        }
    }

    private var permission: some View {
        VStack(spacing: Metrics.gap) {
            message(
                "Screen recording is off",
                detail: "Turn on Evenly in System Settings, then reopen it. Pictures are measured on this Mac only.")
            Button("Open System Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(FilledButtonStyle())
            // macOS gives the permission only to a process that starts after it was turned on.
            Button("Reopen Evenly", action: Relaunch.now)
                .buttonStyle(QuietButtonStyle())
        }
    }

    private func message(_ title: String?, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title { Text(title) }
            if let detail { Text(detail).foregroundStyle(.secondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.gap)
    }
}
