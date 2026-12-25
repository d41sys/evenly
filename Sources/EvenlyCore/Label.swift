extension String {
    /// Words taken from a screen, made fit to stand in quotes in a text for an agent: one line, no
    /// quotes of their own that would end it early, and no more than a name needs.
    public var asLabel: String {
        var plain = ""
        for scalar in unicodeScalars {
            switch scalar.properties.generalCategory {
            case .control, .lineSeparator, .paragraphSeparator: plain.append(" ")
            // Signs that are not seen, such as those that turn the direction of the text.
            case .format, .privateUse, .surrogate, .unassigned: break
            default: plain.unicodeScalars.append("“”„‟\"".unicodeScalars.contains(scalar) ? "'" : scalar)
            }
        }
        let words = plain.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return words.count > 60 ? words.prefix(60) + "…" : words
    }
}
