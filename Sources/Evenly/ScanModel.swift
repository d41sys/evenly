import CoreGraphics
import EvenlyCore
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
    var showsIgnored = false
    private var store = IgnoreStore()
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
        return comparison.counts(suspects: showsSuspects, scan)
    }

    var issues: [Issue] {
        guard let scan else { return [] }
        return scan.certain + (showsSuspects ? scan.suspected : []) + (showsIgnored ? scan.ignored : [])
    }

    /// Those an agent should fix.
    var faults: [Issue] { issues.filter { !$0.isIgnored } }

    /// What is meant in this app.
    var ignoring: [Ignored] { store.content.apps[appID] ?? [] }

    /// Not before the words are read, as the same box would be ignored by its size alone.
    var canIgnore: Bool { store.isReadable && scan?.hasWords == true }

    /// Why nothing is ignored, when that is not by choice.
    var ignoreProblem: String? {
        store.isReadable ? nil : "Nothing is ignored, because Evenly cannot read ignored.json."
    }

    func ignoreOrRestore(_ issue: Issue) {
        guard let scan else { return }
        let isDone = store.change { file in
            if issue.isIgnored { file.restore(issue.entries, of: appID) } else { file.ignore(issue.entries, of: appID) }
        }
        guard isDone else { return }
        hovered = nil
        let changed = scan.ignoring(ignoring)
        if changed.ignored.isEmpty { showsIgnored = false }
        state = .done(changed)
    }
}
