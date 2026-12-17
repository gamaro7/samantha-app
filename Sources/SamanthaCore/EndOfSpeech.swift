import Foundation

/// How long a silence must last before the user has finished.
public enum EndOfSpeech {
    public static let afterCommand = 200
    public static let afterSentence = 400
    public static let afterUnfinished = 900

    /// Words that promise more to come.
    private static let unfinished: Set<String> = [
        "and", "or", "but", "so", "because", "then", "also", "with", "to", "the", "a", "an", "of", "for", "in", "on",
        "at", "from", "my", "your", "if", "when", "that", "which", "um", "uh", "er", "erm", "like",
    ]

    /// Milliseconds of silence to wait for, given what has been heard so far.
    public static func pause(after transcript: String, isCompleteCommand: Bool) -> Int {
        if isCompleteCommand { return afterCommand }
        guard let last = Words.normalized(transcript).last else { return afterSentence }
        let trailsOff = [",", "…", "...", "-", "—"].contains { transcript.trimmingCharacters(in: .whitespaces).hasSuffix($0) }
        return unfinished.contains(last) || trailsOff ? afterUnfinished : afterSentence
    }
}

/// Follows speech and silence from one probability per audio frame.
public struct SpeechTracker: Sendable {
    public enum Change: Equatable, Sendable { case started, stopped }

    /// Two levels, so a voice that hovers around one of them doesn't flicker.
    public static let startLevel: Float = 0.5
    public static let stayLevel: Float = 0.35
    /// Frames in a row needed to start, so a click or a cough isn't speech.
    public static let framesToStart = 2

    public let frameMilliseconds: Int
    public var framesToStart = Self.framesToStart
    public private(set) var isSpeaking = false
    /// Milliseconds since the last frame with speech in it.
    public private(set) var silence = 0
    private var run = 0

    public init(frameMilliseconds: Int) { self.frameMilliseconds = frameMilliseconds }

    /// `stopped` is reported on the first silent frame. How long to wait after it is up to `EndOfSpeech`.
    public mutating func add(_ probability: Float) -> Change? {
        if probability >= (isSpeaking ? Self.stayLevel : Self.startLevel) {
            run += 1
            silence = 0
            guard !isSpeaking, run >= framesToStart else { return nil }
            isSpeaking = true
            return .started
        }
        run = 0
        silence += frameMilliseconds
        guard isSpeaking else { return nil }
        isSpeaking = false
        return .stopped
    }
}
