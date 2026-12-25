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
    var state = State.scanning
    var showsSuspects = false
    var hovered: Issue.ID?
    /// Where each looked-at window is now. One that closed or changed size is not in it.
    var frames: [CGWindowID: CGRect] = [:]

    init(appName: String) {
        self.appName = appName
    }

    var scan: Scan? {
        if case .done(let scan) = state { scan } else { nil }
    }

    var issues: [Issue] {
        guard let scan else { return [] }
        return showsSuspects ? scan.certain + scan.suspected : scan.certain
    }
}
