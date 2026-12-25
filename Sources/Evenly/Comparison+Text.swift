import EvenlyCore

nonisolated extension Comparison {
    /// How many faults had each fate, such as "2 fixed, 1 still there, 1 new".
    func counts(showsSuspects: Bool, _ scan: Scan) -> String {
        let past = past.filter { $0.entry.isCertain || showsSuspects }
        let new = new.count { place in scan.entry(at: place).map { $0.isCertain || showsSuspects } ?? false }
        let parts = [Fate.fixed, .stillThere, .notSeen].map { fate in (past.count { $0.fate == fate }, fate.rawValue) }
            + [(new, "new")]
        let named = parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        return named.isEmpty ? "Nothing to compare" : named.joined(separator: ", ")
    }
}
