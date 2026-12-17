/// Trying a new wake phrase: said three times before it is saved. What the transcriber makes of it is remembered, so
/// it is understood later as well.
public struct WakeTrial: Equatable, Sendable {
    public static let times = 3

    public let phrase: String
    public private(set) var heard = 0
    /// The other spellings that were heard.
    public private(set) var spellings: [String] = []
    /// What was heard last, when it was something else.
    public private(set) var missed: String?

    public init(_ phrase: String) { self.phrase = phrase }

    public var isDone: Bool { heard >= Self.times }

    public mutating func hear(_ text: String) {
        let words = Words.normalized(text), letters = words.joined()
        guard !isDone, !letters.isEmpty else { return }
        let isSame = letters == Words.normalized(phrase).joined(), spelling = words.joined(separator: " ")
        guard isSame || ProfileNames.isVariant(spelling, of: phrase) else { missed = text; return }
        (heard, missed) = (heard + 1, nil)
        if !isSame, !spellings.contains(spelling) { spellings.append(spelling) }
    }
}
