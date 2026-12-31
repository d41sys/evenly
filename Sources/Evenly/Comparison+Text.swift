import EvenlyCore

nonisolated extension Comparison {
    /// The earlier faults to speak of. A suspect that is certain now is one of them, and so is one that
    /// was ignored and is not any more.
    func shown(suspects: Bool, _ scan: Scan) -> [Past] {
        past.filter { item in
            let now = item.now.flatMap(scan.entry(at:))
            let isMeant = item.entry.isIgnored == true ? item.fate != .stillThere || now?.isIgnored == true
                : item.fate != .fixed && now?.isIgnored == true
            return !isMeant && (item.entry.isCertain || suspects || now?.isCertain == true)
        }
    }

    /// The new faults to speak of, in the order of the list.
    func shownNew(suspects: Bool, _ scan: Scan) -> [(place: Place, entry: ScanFile.Entry)] {
        new.sorted { ($0.window, $0.box) < ($1.window, $1.box) }
            .compactMap { place in scan.entry(at: place).map { (place, $0) } }
            .filter { $0.1.isIgnored != true && ($0.1.isCertain || suspects) }
    }

    /// Whether every earlier fault is fixed and no new one is sure.
    func isProven(suspects: Bool, _ scan: Scan) -> Bool {
        shown(suspects: suspects, scan).allSatisfy { $0.fate == .fixed }
            && !shownNew(suspects: suspects, scan).contains { $0.entry.isCertain }
    }

    /// How many faults had each fate, such as "2 fixed, 1 still there, 1 new".
    func counts(suspects: Bool, _ scan: Scan) -> String {
        let past = shown(suspects: suspects, scan)
        let new = shownNew(suspects: suspects, scan).count
        let parts = [Fate.fixed, .stillThere, .notSeen].map { fate in (past.count { $0.fate == fate }, fate.rawValue) }
            + [(new, "new")]
        let named = parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        return named.isEmpty ? "Nothing to compare" : named.joined(separator: ", ")
    }
}
