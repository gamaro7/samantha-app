/// A second line of defence behind echo cancellation: is this her own sentence coming back through the microphone?
public enum EchoCheck {
    /// True when most of what was heard appears, in order, in what she is saying. One or two words are never
    /// treated as echo, so "stop" always gets through even when she has just said it.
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
