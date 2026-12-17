/// What Samantha hears, as it happens.
public enum HearingEvent: Equatable, Sendable {
    /// Someone began to speak.
    case started
    case partial(LiveText)
    /// They may have finished.
    case paused
    /// They finished. `lastSound` is when they went quiet.
    case finished(String, lastSound: ContinuousClock.Instant)
    /// A sound without words in it.
    case nothing
}

/// How closely to listen.
public enum Attention: Sendable {
    /// Only for the wake phrase.
    case asleep
    case awake
    /// She is talking herself, so a short sound isn't yet an interruption.
    case speaking
}

public protocol Ears: Sendable {
    func attend(_ attention: Attention) async
    /// Forgets what was said until now, because it wasn't meant for her.
    func startOver() async
    /// The user let go of the shortcut, so don't wait for a pause.
    func finishNow() async
}

public enum VoiceEvent: Equatable, Sendable {
    /// This sentence can be heard now.
    case began(String)
    /// Everything asked for has been said. `count` is how many sentences she was ever given, so a sentence that
    /// is on its way to her can be told from one she has said.
    case finished(count: Int)
}

public protocol Voice: Sendable {
    /// Adds a sentence after the ones already waiting.
    func say(_ sentence: String, as voice: String) async
    /// Jumps to the next sentence.
    func skip() async
    /// Goes quiet and forgets the rest.
    func stop() async
    /// Pauses in the middle of a word, or goes on from there.
    func hold(_ on: Bool) async
}
