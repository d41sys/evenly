extension String {
    /// Words taken from a screen, made fit to stand in quotes in a text for an agent: one line, no
    /// quotes of their own that would end it early, and no more than a name needs.
    public var asLabel: String {
        var plain = ""
        for scalar in unicodeScalars {
            switch scalar.properties.generalCategory {
            case .control, .lineSeparator, .paragraphSeparator: plain.append(" ")
            // They join the parts of an emoji, and shape words of some languages.
            case .format where scalar == "\u{200D}" || scalar == "\u{200C}": plain.unicodeScalars.append(scalar)
            // Signs that are not seen: they turn the direction of the text, or hide words in it.
            case .format, .privateUse, .surrogate, .unassigned: break
            default: plain.unicodeScalars.append("“”„‟\"".unicodeScalars.contains(scalar) ? "'" : scalar)
            }
        }
        let words = plain.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return words.count > 60 ? words.prefix(60) + "…" : words
    }
}
