import Foundation

public struct FormLayout: Codable, Sendable {
    public enum Kind: String, Codable, Sendable { case field, area, button, checkbox, text }

    public struct Part: Codable, Sendable {
        public let kind: Kind
        public let label: String
        public var shown = ""
        public var clears: [String]
        public var says: String?

        public init(_ kind: Kind, _ label: String, shown: String = "", clears: [String] = [], says: String? = nil) {
            (self.kind, self.label, self.shown, self.clears, self.says) = (kind, label, shown, clears, says)
        }

        public func said(_ first: String) -> String? { says?.replacing("%@", with: first) }

        public var isText: Bool { kind == .field || kind == .area }
    }

    public struct Crowd: Codable, Sendable {
        public let kind: Kind
        public let name: String
        public let rows: Int
        public let columns: Int
        public let after: Int

        public init(_ kind: Kind, _ name: String, rows: Int, columns: Int, after: Int = 0) {
            (self.kind, self.name, self.rows, self.columns, self.after) = (kind, name, rows, columns, after)
        }

        public var count: Int { rows * columns }
        public func label(_ index: Int) -> String { "\(name) \(Self.row(index / columns))\(index % columns + 1)" }

        static func row(_ number: Int) -> String {
            let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
            return number < letters.count ? String(letters[number]) : row(number / letters.count - 1) + String(letters[number % letters.count])
        }
    }

    public var title: String
    public var width: Double
    public var height: Double
    public var tools: [Part]
    public var crowd: Crowd?
    public var parts: [Part]
    public var depth: Int
    public var isWeb: Bool

    public init(
        _ title: String, width: Double = 1_000, height: Double = 700, tools: [Part] = [], crowd: Crowd? = nil, parts: [Part], depth: Int = 0, isWeb: Bool = false
    ) {
        (self.title, self.width, self.height, self.tools, self.crowd, self.parts, self.depth, self.isWeb) = (title, width, height, tools, crowd, parts, depth, isWeb)
    }

    public var texts: [Part] { (tools + parts).filter(\.isText) }

    public static func pressed(_ label: String) -> String { "pressed \(label)" }
    public static func typed(_ label: String, _ text: String) -> String { "typed \(label): \(text)" }
    public static func holds(_ label: String, _ text: String) -> String { "holds \(label): \(text)" }
    public static func missed(_ nearest: String, by distance: Double) -> String { "missed: \(Int(distance.rounded())) pt from \(nearest)" }

    public struct Seen: Sendable {
        public private(set) var pressed: [String] = []
        public private(set) var typedInto: [String] = []
        public private(set) var held: [[String: String]] = []
        public private(set) var last: [String: String] = [:]
        public private(set) var missed: [String] = []

        public init(_ lines: [String]) {
            for line in lines {
                if line.hasPrefix("pressed ") {
                    pressed.append(String(line.dropFirst("pressed ".count)))
                    held.append([:])
                } else if let (label, text) = Self.split(line, after: "typed ") {
                    if !typedInto.contains(label) { typedInto.append(label) }
                    last[label] = text
                } else if let (label, text) = Self.split(line, after: "holds "), !held.isEmpty {
                    held[held.count - 1][label] = text
                } else if line.hasPrefix("missed: ") {
                    missed.append(String(line.dropFirst("missed: ".count)))
                }
            }
        }

        private static func split(_ line: String, after kind: String) -> (String, String)? {
            guard line.hasPrefix(kind), let colon = line.firstRange(of: ": ") else { return nil }
            let label = String(line[line.index(line.startIndex, offsetBy: kind.count)..<colon.lowerBound])
            return (label, String(line[colon.upperBound...]).replacing("\\n", with: "\n"))
        }

        public func held(at press: String) -> [String: String]? { pressed.lastIndex(of: press).map { held[$0] } }
    }
}
