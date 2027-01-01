import CoreGraphics

/// The sides of a box, in the order they are read out.
public enum Side: String, CaseIterable, Sendable, Codable {
    case top, bottom, left, right

    var opposite: Side {
        switch self {
        case .top: .bottom
        case .bottom: .top
        case .left: .right
        case .right: .left
        }
    }
}

/// One number for each side of a box.
public struct Sides<Value: Sendable>: Sendable {
    public var top: Value, bottom: Value, left: Value, right: Value

    public subscript(side: Side) -> Value {
        get {
            switch side {
            case .top: top
            case .bottom: bottom
            case .left: left
            case .right: right
            }
        }
        set {
            switch side {
            case .top: top = newValue
            case .bottom: bottom = newValue
            case .left: left = newValue
            case .right: right = newValue
            }
        }
    }
}

extension Sides: Equatable where Value: Equatable {}

/// The radius of each corner of a box, in pixels.
public struct Corners: Sendable {
    public var topLeft: Double, topRight: Double, bottomLeft: Double, bottomRight: Double
}

/// A rounded rectangle seen in a picture: a button, a field, a card. Everything in it is in
/// pixels of the picture; an edge that falls inside a pixel is a fraction.
struct Box {
    /// The outer edge, with the line around the box when it has one.
    var minX: Double, minY: Double, maxX: Double, maxY: Double
    var corners: Corners
    /// Whether what is inside the line has the colour of what is outside it.
    var isHollow: Bool
    /// False when a side goes over into a shadow of nearly its own colour, so that it is not known to
    /// the pixel where the box ends.
    var isSharp = true

    var width: Double { maxX - minX }
    var height: Double { maxY - minY }

    /// Whether this is a circle, or an oval such as the inside of a large letter O.
    var isRound: Bool {
        let radius = (corners.topLeft + corners.topRight + corners.bottomLeft + corners.bottomRight) / 4
        return max(width, height) <= 1.4 * min(width, height) && radius >= min(width, height) * 0.4
    }

    /// Whether no corner is rounded, give or take a pixel.
    var isSquare: Bool { max(corners.topLeft, corners.topRight, corners.bottomLeft, corners.bottomRight) < 1 }

    /// Whether one end is square and the other round: a part of a longer bar, cut off by an upright line.
    var isCutAcross: Bool {
        let left = max(corners.topLeft, corners.bottomLeft), right = max(corners.topRight, corners.bottomRight)
        return min(left, right) < 1 && max(left, right) >= 4
    }

    /// Whether the top is square and the bottom round, or the other way round: a part of a taller
    /// box, cut off by a level line, such as the bar at the top of a card.
    var isCutDown: Bool {
        let top = max(corners.topLeft, corners.topRight), bottom = max(corners.bottomLeft, corners.bottomRight)
        return min(top, bottom) < 1 && max(top, bottom) >= 4
    }

    /// Where it is, in points.
    func rect(scale: Double) -> CGRect {
        CGRect(x: minX / scale, y: minY / scale, width: width / scale, height: height / scale)
    }

    func holds(_ other: Box) -> Bool {
        other.minX >= minX && other.minY >= minY && other.maxX <= maxX && other.maxY <= maxY
    }

    func gap(to outer: Box, _ side: Side) -> Double {
        switch side {
        case .top: minY - outer.minY
        case .bottom: outer.maxY - maxY
        case .left: minX - outer.minX
        case .right: outer.maxX - maxX
        }
    }

    /// How far in from a side its edge is at a place along that side, where a corner curves.
    func inset(_ side: Side, at place: Double) -> Double {
        let isRow = side == .top || side == .bottom
        let fromStart = place - (isRow ? minX : minY), fromEnd = (isRow ? maxX : maxY) - place
        let (first, last) = switch side {
        case .top: (corners.topLeft, corners.topRight)
        case .bottom: (corners.bottomLeft, corners.bottomRight)
        case .left: (corners.topLeft, corners.bottomLeft)
        case .right: (corners.topRight, corners.bottomRight)
        }
        func inset(_ radius: Double, _ away: Double) -> Double {
            away >= radius ? 0 : radius - (radius * radius - (radius - away) * (radius - away)).squareRoot()
        }
        return max(inset(first, max(fromStart, 0)), inset(last, max(fromEnd, 0)))
    }
}
