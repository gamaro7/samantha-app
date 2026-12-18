public struct LiveText: Equatable, Sendable {
    public private(set) var settled: [String] = []
    public private(set) var changing: [String] = []
    private var previous: [String] = []

    public init() {}
    public init(final text: String) { settled = Self.words(text) }
    public init(settled: [String], changing: [String]) { (self.settled, self.changing) = (settled, changing) }

    public var text: String { (settled + changing).joined(separator: " ") }
    public var isEmpty: Bool { settled.isEmpty && changing.isEmpty }

    public mutating func add(_ pass: String) {
        let words = Self.words(pass)
        var agreed = zip(words, previous).prefix { Words.normalized($0) == Words.normalized($1) }.count
        agreed = min(agreed, words.count - 1)
        if agreed > settled.count { settled += words[settled.count..<agreed] }
        changing = Array(words.dropFirst(settled.count))
        previous = words
    }

    public func dropping(_ count: Int) -> LiveText {
        var rest = self
        rest.settled = Array(settled.dropFirst(count))
        rest.changing = Array(changing.dropFirst(max(0, count - settled.count)))
        rest.previous = Array(previous.dropFirst(count))
        return rest
    }

    static func words(_ text: String) -> [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }
}
