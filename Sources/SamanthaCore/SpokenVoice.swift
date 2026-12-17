/// The English voices of Kokoro, as a list to choose from.
public struct SpokenVoice: Equatable, Identifiable, Sendable {
    /// As in a profile: `af_aoede`.
    public let id: String
    public let name: String
    public let isBritish: Bool, isFemale: Bool

    /// "British, male"
    public var about: String { "\(isBritish ? "British" : "American"), \(isFemale ? "female" : "male")" }

    private init(_ id: String) {
        self.id = id
        (isBritish, isFemale) = (id.hasPrefix("b"), id.dropFirst().hasPrefix("f"))
        name = id.dropFirst(3).capitalized
    }

    public static let all = [
        "af_alloy", "af_aoede", "af_bella", "af_heart", "af_jessica", "af_kore", "af_nicole", "af_nova", "af_river", "af_sarah", "af_sky",
        "am_adam", "am_echo", "am_eric", "am_fenrir", "am_liam", "am_michael", "am_onyx", "am_puck", "am_santa",
        "bf_alice", "bf_emma", "bf_isabella", "bf_lily", "bm_daniel", "bm_fable", "bm_george", "bm_lewis",
    ].map(SpokenVoice.init)

    public static subscript(id: String) -> SpokenVoice? { all.first { $0.id == id } }
}
