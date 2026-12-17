import Foundation
import SamanthaCore

/// Says sentences one after another, making the next while the last is heard.
public actor Speaker: Voice {
    public typealias Synthesis = @Sendable (_ sentence: String, _ voice: String) -> AsyncThrowingStream<[Float], Error>

    public nonisolated let events: AsyncStream<VoiceEvent>
    private let send: AsyncStream<VoiceEvent>.Continuation

    private struct Sentence { let id: Int, text: String, voice: String }
    private struct Piece { var id: Int; let sentence: Sentence, samples: [Float]; var isHanded = false }

    private let synthesis: Synthesis
    /// What speaks when `synthesis` can't.
    private let fallback: @Sendable (_ sentence: String) -> AsyncThrowingStream<[Float], Error>
    private let output: any SpeechOutput
    private var waiting: [Sentence] = []
    private var making: Sentence?
    private var maker: Task<Void, Never>?
    /// Not heard to the end yet, oldest first.
    private var playing: [Piece] = []
    private var handing: Task<Void, Never>?
    private var silencing = 0
    private var isHeld = false
    private var audible: Int?
    private var count = 0
    /// Every sentence she was ever given.
    private var given = 0

    /// Without `fallback`, the voice built into macOS is the second choice.
    public init(
        output: any SpeechOutput, fallback: (@Sendable (_ sentence: String) -> AsyncThrowingStream<[Float], Error>)? = nil,
        synthesis: @escaping Synthesis
    ) {
        (self.output, self.synthesis, self.fallback) = (output, synthesis, fallback ?? { SystemVoice.speak($0) })
        (events, send) = AsyncStream.makeStream()
    }

    /// Without `voice`, the voice built into macOS says everything.
    public init(output: any SpeechOutput, voice: KokoroVoice?) {
        self.init(output: output) { sentence, name in
            voice?.speak(sentence, voice: name) ?? SystemVoice.speak(sentence)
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

    /// Starts over with what hasn't been heard, after the output lost it.
    public func playAgain() async {
        await silence()
        if isHeld { await output.hold(true) }
        // New numbers, in case the output still reports an old piece as played.
        for i in playing.indices { (playing[i].id, playing[i].isHanded) = (next(), false) }
        announce()
        hand()
    }

    /// Waits for a piece that is on its way to the output, or it would arrive after the silence and be heard.
    private func silence() async {
        silencing += 1
        await handing?.value
        await output.silence()
        silencing -= 1
    }

    // MARK: - Making

    private func next() -> Int { count += 1; return count }

    /// Leaves the sentence being made and goes on with the others.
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
                // Saying half a sentence twice would be worse than leaving it, so the second voice only covers silence.
                if await !make(sentence, synthesis(sentence.text, sentence.voice)), !Task.isCancelled,
                    await !make(sentence, fallback(sentence.text)), !Task.isCancelled {
                    // Without any voice the answer can still be read. This is how long that takes.
                    let seconds = max(1.5, Double(sentence.text.count) * 0.06)
                    add([Float](repeating: 0, count: Int(KokoroVoice.sampleRate * seconds)), sentence, isSilent: true)
                }
                guard !Task.isCancelled else { return }
                making = nil
            }
            guard !Task.isCancelled else { return }
            maker = nil
            finishIfDone()
        }
    }

    /// Returns whether there was any sound.
    private func make(_ sentence: Sentence, _ sound: AsyncThrowingStream<[Float], Error>) async -> Bool {
        var hasSound = false
        do {
            for try await samples in sound where !samples.isEmpty {
                guard !Task.isCancelled else { break }
                hasSound = true
                add(samples, sentence)
            }
        } catch {}
        return hasSound
    }

    // MARK: - Playing

    private func add(_ samples: [Float], _ sentence: Sentence, isSilent: Bool = false) {
        // Kokoro starts every sentence with about 0.2 s of silence. That is a good pause between two sentences, but
        // before the first one it only makes her slower.
        let samples = playing.isEmpty && !isSilent ? Silence.trimmingLead(samples, keep: Int(KokoroVoice.sampleRate / 50)) : samples
        guard !samples.isEmpty else { return }
        playing.append(Piece(id: next(), sentence: sentence, samples: samples))
        announce()
        hand()
    }

    /// Gives the output what it hasn't had yet. Only one of these runs at a time, so the order is always right.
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
        // Pieces are heard in order, so the ones before this have been heard as well.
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
