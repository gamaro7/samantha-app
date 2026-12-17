/// A version such as "1.2" or "v1.2.3". Missing parts count as zero.
public struct AppVersion: Comparable, Sendable {
    private let parts: [Int]

    /// Nil for anything with letters in it, such as "1.0-beta".
    public init?(_ text: String) {
        let parts = text.drop { $0 == "v" }.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard (1...4).contains(parts.count), parts.allSatisfy({ ($0 ?? -1) >= 0 }) else { return nil }
        self.parts = parts.map { $0! } + Array(repeating: 0, count: 4 - parts.count)
    }

    public static func < (a: AppVersion, b: AppVersion) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}
