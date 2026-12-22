import Foundation

public actor SpeechRoute: SpeechOutput {
    public enum ToPhone: Equatable, Sendable {
        case voice(Int, Data)
        case hold(Bool)
        case silence
    }

    private let mac: any SpeechOutput
    private var phone: (@Sendable (ToPhone) -> Void)?
    private var count = 0
    private var waiting: [Int: @Sendable () -> Void] = [:]

    public init(mac: any SpeechOutput) { self.mac = mac }

    public func usePhone(_ phone: (@Sendable (ToPhone) -> Void)?) {
        self.phone = phone
        waiting = [:]
    }

    public func play(_ samples: [Float], played: @escaping @Sendable () -> Void) async {
        guard let phone else { return await mac.play(samples, played: played) }
        guard !samples.isEmpty, let flac = try? Flac.encode(samples, rate: KokoroVoice.sampleRate) else { return played() }
        count += 1
        waiting[count] = played
        phone(.voice(count, flac))
    }

    public func played(_ id: Int) { waiting.removeValue(forKey: id)?() }

    public func hold(_ on: Bool) async {
        await mac.hold(on)
        phone?(.hold(on))
    }

    public func silence() async {
        await mac.silence()
        waiting = [:]
        phone?(.silence)
    }
}
