/// The sizes of the list, so that every curve and gap comes from the same two numbers.
enum Metrics {
    static let gap = 8.0
    static let outerRadius = 18.0
    /// Shares its centre with the panel's corner.
    static let innerRadius = outerRadius - gap
    static let rowHeight = 46.0
    static let buttonHeight = 32.0
    static let iconButtonSize = 24.0
}
