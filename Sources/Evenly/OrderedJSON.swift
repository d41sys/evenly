import Foundation

/// A JSON file that a person wrote: its keys stay in their order and its numbers and words as they were
/// typed, so that a change to it is only that change.
nonisolated enum OrderedJSON: Equatable {
    struct Member: Equatable {
        /// With its quotes.
        var key: String
        var value: OrderedJSON
    }

    case object([Member])
    case array([OrderedJSON])
    /// A number, a word or a text with its quotes.
    case literal(String)

    /// Nil when it is no JSON, also when it has comments.
    init?(_ data: Data) {
        guard (try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)) != nil else { return nil }
        var rest = Array(data)[...]
        self.init(&rest)
    }

    /// Reads what is known to be right.
    private init(_ rest: inout ArraySlice<UInt8>) {
        func skip(_ signs: String) { rest = rest.drop { signs.utf8.contains($0) } }
        func text() -> String {
            let start = rest
            guard rest.first == UInt8(ascii: "\"") else {
                rest = rest.drop { !",]} \t\r\n".utf8.contains($0) }
                return String(decoding: start[..<rest.startIndex], as: UTF8.self)
            }
            rest.removeFirst()
            while let byte = rest.popFirst(), byte != UInt8(ascii: "\"") {
                if byte == UInt8(ascii: "\\") { rest.removeFirst() }
            }
            return String(decoding: start[..<rest.startIndex], as: UTF8.self)
        }
        let space = " \t\r\n"
        skip(space)
        switch rest.first {
        case UInt8(ascii: "{"):
            rest.removeFirst()
            var members: [Member] = []
            skip(space)
            while rest.first != UInt8(ascii: "}") {
                let key = text()
                skip(space + ":")
                members.append(Member(key: key, value: OrderedJSON(&rest)))
                skip(space + ",")
            }
            rest.removeFirst()
            self = .object(members)
        case UInt8(ascii: "["):
            rest.removeFirst()
            var items: [OrderedJSON] = []
            skip(space)
            while rest.first != UInt8(ascii: "]") {
                items.append(OrderedJSON(&rest))
                skip(space + ",")
            }
            rest.removeFirst()
            self = .array(items)
        default: self = .literal(text())
        }
    }

    static func text(_ text: String) -> OrderedJSON {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        return .literal(String(decoding: (try? encoder.encode(text)) ?? Data(#""""#.utf8), as: UTF8.self))
    }

    /// The value of a key of an object. Setting nil takes the key away.
    subscript(key: String) -> OrderedJSON? {
        get {
            guard case .object(let members) = self else { return nil }
            return members.first { $0.key == "\"\(key)\"" }?.value
        }
        set {
            guard case .object(var members) = self else { return }
            let index = members.firstIndex { $0.key == "\"\(key)\"" }
            switch (index, newValue) {
            case (let index?, let value?): members[index].value = value
            case (let index?, nil): members.remove(at: index)
            case (nil, let value?): members.append(Member(key: "\"\(key)\"", value: value))
            case (nil, nil): break
            }
            self = .object(members)
        }
    }

    /// With two spaces for each level, as Claude Code writes its settings.
    func formatted(_ margin: String = "") -> String {
        func block(_ open: String, _ lines: [String], _ close: String) -> String {
            lines.isEmpty ? open + close : "\(open)\n" + lines.map { "\(margin)  \($0)" }.joined(separator: ",\n") + "\n\(margin)\(close)"
        }
        return switch self {
        case .literal(let text): text
        case .array(let items): block("[", items.map { $0.formatted(margin + "  ") }, "]")
        case .object(let members): block("{", members.map { "\($0.key): \($0.value.formatted(margin + "  "))" }, "}")
        }
    }
}
