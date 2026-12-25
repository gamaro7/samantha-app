public enum EchoCheck {
    public static func isEnd(heard: String, of speech: String) -> Bool {
        let heard = Words.normalized(heard)
        return !heard.isEmpty && Words.normalized(speech).suffix(heard.count) == heard[...]
    }

    public static func isHers(yes: String, of speech: String) -> Bool {
        let words = Words.normalized(yes), hers = Words.normalized(speech), rest = words.filter { !hers.contains($0) }
        return hers.indices.contains { hers[$0...].starts(with: words) } || isEcho(heard: yes, of: speech) && Question.answer(rest.joined(separator: " ")) != true
    }

    public static func isEcho(heard: String, of speech: String) -> Bool {
        let heard = Words.normalized(heard), speech = Words.normalized(speech)
        guard heard.count >= 3, !speech.isEmpty else { return false }
        var row = [Int](repeating: 0, count: speech.count + 1)
        for word in heard {
            var diagonal = 0
            for (j, other) in speech.enumerated() {
                let best = word == other ? diagonal + 1 : max(row[j + 1], row[j])
                diagonal = row[j + 1]
                row[j + 1] = best
            }
        }
        return Double(row[speech.count]) / Double(heard.count) > 0.6
    }
}
