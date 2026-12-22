public enum HearingEvent: Equatable, Sendable {
    case started
    case partial(LiveText)
    case paused
    case finished(String, lastSound: ContinuousClock.Instant)
    case nothing
    case failed(String)
}

public enum Attention: Sendable {
    case asleep
    case awake
    case speaking
}

public protocol Ears: Sendable {
    func attend(_ attention: Attention) async
    func startOver() async
    func finishNow() async
}

public enum VoiceEvent: Equatable, Sendable {
    case began(String)
    case failed(String)
    case finished(count: Int)
}

public protocol Voice: Sendable {
    func say(_ sentence: String, as voice: String) async
    func skip() async
    func stop() async
    func hold(_ on: Bool) async
}
