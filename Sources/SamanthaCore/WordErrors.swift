import Foundation

public enum Words {
    /// Lowercased words without punctuation. Apostrophes inside a word are kept.
    public static func normalized(_ text: String) -> [String] {
        text.lowercased()
            .replacing("’", with: "'")
            .split { !($0.isLetter || $0.isNumber || $0 == "'") }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'")) }
            .filter { !$0.isEmpty }
    }

    /// Insertions, deletions and substitutions needed to turn `heard` into `expected`.
    public static func errors(expected: [String], heard: [String]) -> Int {
        var row = Array(0...heard.count)
        for (i, word) in expected.enumerated() {
            var diagonal = row[0]
            row[0] = i + 1
            for (j, other) in heard.enumerated() {
                let cost = min(row[j + 1] + 1, row[j] + 1, diagonal + (word == other ? 0 : 1))
                diagonal = row[j + 1]
                row[j + 1] = cost
            }
        }
        return row[heard.count]
    }
}
