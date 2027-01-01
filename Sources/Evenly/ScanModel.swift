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
    var state = State.scanning {
        // The boxes are others now, and a row that is gone is not left by the pointer.
        didSet {
            (hoveredOnScreen, asked) = (nil, nil)
            if !issues.contains(where: { $0.id == hoveredInList }) { hoveredInList = nil }
        }
    }
    var showsSuspects = false
    var showsIgnored = false
    private var store = IgnoreStore()
    /// Whether the app is being measured once more, with what was found before still in sight.
    var isMeasuring = false
    /// Whether the words are still being read. Without them the next scan could not be compared.
    var isReading = false
    /// The fault whose row is under the pointer, and the one whose mark is.
    var hoveredInList: Issue.ID?
    private(set) var hoveredOnScreen: Issue.ID?
    /// The box under the pointer while the Option key is down.
    private(set) var asked: (window: CGWindowID, spot: Spot)?
    /// Where each looked-at window is now. One that closed or changed size is not in it.
    var frames: [CGWindowID: CGRect] = [:]

    var hovered: Issue.ID? { hoveredInList ?? hoveredOnScreen }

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
        guard !comparison.shown(suspects: showsSuspects, scan).isEmpty || !comparison.shownNew(suspects: showsSuspects, scan).isEmpty
        else { return nil }
        return comparison.counts(suspects: showsSuspects, scan)
    }

    /// Takes note of what is under the pointer; nil when it is over the list. `isAsking` is whether the
    /// Option key is down.
    func point(at place: CGPoint?, isAsking: Bool) {
        // The windows are front first, and one hides what is under it.
        let window = place.flatMap { place in scan?.shots.first { frames[$0.id]?.contains(place) == true }?.id }
        var fault: Issue.ID?, asked: (window: CGWindowID, spot: Spot)?
        if let place, let window, let frame = frames[window] {
            let place = CGPoint(x: place.x - frame.minX, y: place.y - frame.minY)
            if isAsking {
                asked = scan?.spot(at: place, in: window).map { (window, $0) }
            } else {
                func size(_ mark: Mark) -> Double { mark.finding.inner.width * mark.finding.inner.height }
                let covering = issues.flatMap { issue in
                    issue.marks.filter { $0.window == window && $0.finding.covers(place) }.map { (id: issue.id, size: size($0)) }
                }
                fault = covering.min { $0.size < $1.size }?.id
            }
        }
        // The pointer moves often, and each change draws the whole screen.
        if fault != hoveredOnScreen { hoveredOnScreen = fault }
        if asked?.window != self.asked?.window || asked?.spot != self.asked?.spot { self.asked = asked }
    }

    var issues: [Issue] {
        guard let scan else { return [] }
        return scan.certain + (showsSuspects ? scan.suspected : []) + (showsIgnored ? scan.ignored : [])
    }

    /// Whether there is something to measure again. Without the permission there is not, until Evenly is
    /// opened again.
    var isMeasured: Bool {
        switch state {
        case .done, .failed: true
        case .scanning, .needsPermission: false
        }
    }

    var canMeasureAgain: Bool { isMeasured && !isMeasuring && !isReading }

    /// Those an agent should fix.
    var faults: [Issue] { issues.filter { !$0.isIgnored } }

    /// What is meant in this app.
    var ignoring: [Ignored] { store.content.apps[appID] ?? [] }

    /// Not before the words are read, as the same box would be ignored by its size alone.
    var canIgnore: Bool { store.problem != .unreadable && scan?.hasWords == true }

    /// Why the list of what is meant is not as the person wants it.
    var ignoreProblem: String? {
        switch store.problem {
        case nil: nil
        case .unreadable: "Nothing is ignored, because Evenly cannot read ignored.json."
        case .unwritable: "That was not saved, because Evenly cannot write ignored.json."
        }
    }

    func ignoreOrRestore(_ issue: Issue) {
        guard let scan else { return }
        let title = scan.shots.first { $0.id == issue.marks[0].window }?.title
        store.change { file in
            if issue.isIgnored { file.restore(issue.entries, of: appID) } else { file.ignore(issue.entries, of: appID, window: title) }
        }
        hoveredInList = nil
        let changed = scan.ignoring(ignoring)
        if changed.ignored.isEmpty { showsIgnored = false }
        state = .done(changed)
    }

    /// Why an ignored gap is meant; empty when nobody wrote it down.
    func reason(of issue: Issue) -> String {
        let entries = issue.entries
        return ignoring.first { item in entries.contains(where: item.fits) }?.reason ?? ""
    }

    func explain(_ issue: Issue, _ reason: String) {
        guard reason != self.reason(of: issue) else { return }
        store.change { $0.explain(issue.entries, of: appID, reason) }
    }

    /// How many places a press of the button on a row changes. It may be more than are in the row, as a
    /// gap that is half a point off is another row and the same to the list.
    func reach(of issue: Issue) -> Int {
        guard let scan else { return 0 }
        let meant = Set(issue.entries.map { Ignored($0) })
        return (issue.isIgnored ? scan.ignored : scan.certain + scan.suspected).flatMap(\.entries)
            .count { entry in meant.contains { $0.fits(entry) } }
    }
}
