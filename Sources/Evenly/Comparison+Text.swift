import EvenlyCore

nonisolated extension Comparison {
    /// The earlier faults to speak of. A suspect that is certain now is one of them.
    func shown(suspects: Bool, _ scan: Scan) -> [Past] {
        past.filter { $0.entry.isCertain || suspects || $0.now.flatMap(scan.entry(at:))?.isCertain == true }
    }

    /// How many faults had each fate, such as "2 fixed, 1 still there, 1 new".
    func counts(suspects: Bool, _ scan: Scan) -> String {
        let past = shown(suspects: suspects, scan)
        let new = new.count { place in scan.entry(at: place).map { $0.isCertain || suspects } ?? false }
        let parts = [Fate.fixed, .stillThere, .notSeen].map { fate in (past.count { $0.fate == fate }, fate.rawValue) }
            + [(new, "new")]
        let named = parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        return named.isEmpty ? "Nothing to compare" : named.joined(separator: ", ")
    }
}
