import CoreGraphics
import Observation

/// What the list and the marks on the screen both show.
@Observable
final class ScanModel {
    enum State {
        case scanning
        case needsPermission
        case failed(String)
        case done(Scan)
    }

    let appName: String
    /// What the command line finds the app by.
    let appID: String
    var state = State.scanning
    var showsSuspects = false
    var hovered: Issue.ID?
    /// Where each looked-at window is now. One that closed or changed size is not in it.
    var frames: [CGWindowID: CGRect] = [:]

    init(appName: String, appID: String) {
        self.appName = appName
        self.appID = appID
    }

    var scan: Scan? {
        if case .done(let scan) = state { scan } else { nil }
    }

    /// What became of the last scan's faults, as long as any of them is on this page at all.
    var changes: String? {
        guard let scan, let comparison = scan.comparison, comparison.past.contains(where: { $0.fate != .notSeen })
        else { return nil }
        return comparison.counts(showsSuspects: showsSuspects, scan)
    }

    var issues: [Issue] {
        guard let scan else { return [] }
        return showsSuspects ? scan.certain + scan.suspected : scan.certain
    }
}
