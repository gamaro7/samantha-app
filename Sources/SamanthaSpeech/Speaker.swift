import Foundation
import SamanthaCore

public actor Speaker: Voice {
    public typealias Synthesis = @Sendable (_ sentence: String, _ voice: String) -> AsyncThrowingStream<[Float], Error>

    public nonisolated let events: AsyncStream<VoiceEvent>
    private let send: AsyncStream<VoiceEvent>.Continuation

    private struct Sentence { let id: Int, text: String, voice: String }
    private struct Piece { var id: Int; let sentence: Sentence, samples: [Float]; var isHanded = false }

    private let synthesis: Synthesis
    private let output: any SpeechOutput
    private var waiting: [Sentence] = []
    private var making: Sentence?
    private var maker: Task<Void, Never>?
    private var playing: [Piece] = []
    private var handing: Task<Void, Never>?
    private var silencing = 0
    private var isHeld = false
    private var audible: Int?
    private var count = 0
    private var given = 0

    public init(output: any SpeechOutput, synthesis: @escaping Synthesis) {
        (self.output, self.synthesis) = (output, synthesis)
        (events, send) = AsyncStream.makeStream()
    }

    public init(output: any SpeechOutput, voice: Result<any Synthesizer, VoiceFailure>) {
        self.init(output: output) { sentence, name in
            switch voice {
            case .success(let voice): voice.speak(sentence, voice: name)
            case .failure(let failure): AsyncThrowingStream { $0.finish(throwing: failure) }
            }
        }
    }

    public func say(_ sentence: String, as voice: String) {
        given += 1
        waiting.append(Sentence(id: next(), text: sentence, voice: voice))
        if maker == nil { make() }
    }

    public func skip() async {
        guard let current = audible ?? making?.id else { return }
        if making?.id == current { makeRest() }
        playing.removeAll { $0.sentence.id == current }
        audible = nil
        await playAgain()
        finishIfDone()
    }

    public func stop() async {
        maker?.cancel()
        (maker, making, waiting, playing, audible) = (nil, nil, [], [], nil)
        isHeld = false
        await silence()
    }

    public func hold(_ on: Bool) async {
        isHeld = on
        await output.hold(on)
    }

    public func playAgain() async {
        await silence()
        if isHeld { await output.hold(true) }
        for i in playing.indices { (playing[i].id, playing[i].isHanded) = (next(), false) }
        announce()
        hand()
    }

    private func silence() async {
        silencing += 1
        await handing?.value
        await output.silence()
        silencing -= 1
    }

    private func next() -> Int { count += 1; return count }

    private func makeRest() {
        maker?.cancel()
        (maker, making) = (nil, nil)
        if !waiting.isEmpty { make() }
    }

    private func make() {
        maker = Task {
            while !Task.isCancelled, !waiting.isEmpty {
                let sentence = waiting.removeFirst()
                making = sentence
                if let failure = await make(sentence), !Task.isCancelled {
                    send.yield(.failed(failure.description))
                }
                guard !Task.isCancelled else { return }
                making = nil
            }
            guard !Task.isCancelled else { return }
            maker = nil
            finishIfDone()
        }
    }

    private func make(_ sentence: Sentence) async -> VoiceFailure? {
        var failure: VoiceFailure?
        for _ in 1...Retry.tries where !Task.isCancelled {
            var hasSound = false
            do {
                for try await samples in synthesis(sentence.text, sentence.voice) where !samples.isEmpty {
                    guard !Task.isCancelled else { return nil }
                    hasSound = true
                    add(samples, sentence)
                }
                guard !hasSound, sentence.text.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
                failure = VoiceFailure("Kokoro made no sound for “\(sentence.text)”")
            } catch {
                failure = VoiceFailure(error)
                if hasSound { return failure }
            }
        }
        return failure
    }

    private func add(_ samples: [Float], _ sentence: Sentence) {
        let samples = playing.isEmpty ? Silence.trimmingLead(samples, keep: Int(KokoroVoice.sampleRate / 50)) : samples
        guard !samples.isEmpty else { return }
        playing.append(Piece(id: next(), sentence: sentence, samples: samples))
        announce()
        hand()
    }

    private func hand() {
        guard handing == nil, silencing == 0 else { return }
        handing = Task {
            while silencing == 0, let i = playing.firstIndex(where: { !$0.isHanded }) {
                playing[i].isHanded = true
                let id = playing[i].id
                await output.play(playing[i].samples) { Task { await self.played(id) } }
            }
            handing = nil
        }
    }

    private func played(_ id: Int) {
        guard let i = playing.firstIndex(where: { $0.id == id }) else { return }
        playing.removeFirst(i + 1)
        announce()
        finishIfDone()
    }

    private func announce() {
        guard let first = playing.first, first.sentence.id != audible else { return }
        audible = first.sentence.id
        send.yield(.began(first.sentence.text))
    }

    private func finishIfDone() {
        guard playing.isEmpty, maker == nil, waiting.isEmpty else { return }
        audible = nil
        send.yield(.finished(count: given))
    }
}
