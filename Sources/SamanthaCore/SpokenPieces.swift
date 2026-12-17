import Foundation

/// Cuts a long sentence where a speaker would breathe, so she starts sooner. Kokoro makes up to about six seconds
/// of speech in one fast pass and slows down sharply past that.
public enum SpokenPieces {
    /// About what fits in one fast pass.
    static let longest = 80
    /// The first piece decides how long the user waits, so it is shorter.
    static let longestFirst = 60
    /// Shorter pieces sound clipped.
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

    /// The last pause that leaves both sides long enough, or the last joining word when there is no pause.
    private static func cut(_ text: String, _ limit: Int) -> String.Index? {
        let start = text.index(text.startIndex, offsetBy: shortest)
        let end = text.index(text.startIndex, offsetBy: min(limit, text.count - shortest))
        guard start < end else { return nil }
        var pause: String.Index?
        var i = start
        while i < end {
            let next = text.index(after: i)
            // The space after the mark keeps "1,000" and "10:30" whole.
            if ",;:—–".contains(text[i]), next < text.endIndex, text[next] == " " { pause = next }
            i = next
        }
        return pause ?? joiners.compactMap { text.range(of: $0, options: .backwards, range: start..<end)?.lowerBound }.max()
    }
}
