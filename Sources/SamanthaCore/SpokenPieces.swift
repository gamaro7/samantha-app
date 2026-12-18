import Foundation

public enum SpokenPieces {
    static let longest = 80
    static let longestFirst = 60
    static let shortest = 18

    private static let joiners = [" and ", " but ", " because ", " so ", " which ", " while ", " then ", " or "]

    public static func split(_ sentence: String) -> [String] {
        var pieces: [String] = []
        var rest = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        while true {
            let limit = pieces.isEmpty ? longestFirst : longest
            guard rest.count > limit, let cut = cut(rest, limit) else { break }
            pieces.append(rest[..<cut].trimmingCharacters(in: .whitespaces))
            rest = rest[cut...].trimmingCharacters(in: .whitespaces)
        }
        if !rest.isEmpty { pieces.append(rest) }
        return pieces
    }

    private static func cut(_ text: String, _ limit: Int) -> String.Index? {
        let start = text.index(text.startIndex, offsetBy: shortest)
        let end = text.index(text.startIndex, offsetBy: min(limit, text.count - shortest))
        guard start < end else { return nil }
        var pause: String.Index?
        var i = start
        while i < end {
            let next = text.index(after: i)
            if ",;:—–".contains(text[i]), next < text.endIndex, text[next] == " " { pause = next }
            i = next
        }
        return pause ?? joiners.compactMap { text.range(of: $0, options: .backwards, range: start..<end)?.lowerBound }.max()
    }
}
