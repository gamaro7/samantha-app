import Foundation
import SamanthaCore

public protocol SpeechEars: Ears {
    var events: AsyncStream<HearingEvent> { get }
    func hear(_ frame: AudioEngine.Frame) async throws
    func reset() async throws
    func keepOpen(_ on: Bool) async
}

public actor Listener: SpeechEars {
    private static let rate = Int(AudioEngine.listeningRate)
    private static let lead = rate / 2
    private static let interval = rate / 4
    private static let longest = rate * 14
    private static let draftAfter = 96
    private static let newVoiceLead = rate / 8
    private static let context = rate * 5

    public nonisolated let events: AsyncStream<HearingEvent>
    private let send: AsyncStream<HearingEvent>.Continuation

    private let detector: VoiceDetector
    private let transcriber: Transcriber
    private let wakePhrases: @Sendable () -> [WakePhrase]
    private let isComplete: @Sendable (String) -> Bool

    private var attention = Attention.asleep
    private var tracker = SpeechTracker(frameMilliseconds: VoiceDetector.frameMilliseconds)
    private var newVoice = NewVoice()
    private var recent: [Float] = []

    private struct Utterance {
        let id: Int
        var samples: [Float]
        var lastSound: ContinuousClock.Instant
        var checks = WakeChecks(voiceAt: Listener.lead, from: 0)
        var before: [String] = []
        var live = LiveText()
        var covered = 0
        var isPassRunning = false
        var turn = 0
        var draftTurn = -1
        var draft: String?
        var mustFinish = false
        var hasFailed = false
    }
    private var utterance: Utterance?
    private var isKeptOpen = false
    private var count = 0
    private var passes: [Task<Void, Never>] = []

    public init(
        detector: sending VoiceDetector, transcriber: Transcriber, wakePhrases: @escaping @Sendable () -> [WakePhrase] = { [] },
        isComplete: @escaping @Sendable (String) -> Bool = { _ in false }
    ) {
        self.detector = detector
        self.transcriber = transcriber
        self.wakePhrases = wakePhrases
        self.isComplete = isComplete
        (events, send) = AsyncStream.makeStream()
    }

    public static func load(
        wakePhrases: @escaping @Sendable () -> [WakePhrase] = { [] }, isComplete: @escaping @Sendable (String) -> Bool = { _ in false }
    ) async throws -> Listener {
        Listener(detector: try await VoiceDetector.load(), transcriber: try await Transcriber.load(), wakePhrases: wakePhrases, isComplete: isComplete)
    }

    public func attend(_ attention: Attention) {
        self.attention = attention
        tracker.framesToStart = attention == .speaking ? 5 : SpeechTracker.framesToStart
    }

    public func finishNow() {
        if utterance != nil { utterance?.mustFinish = true } else { send.yield(.nothing) }
    }

    public func keepOpen(_ on: Bool) { isKeptOpen = on }

    public func startOver() {
        recent = []
        if tracker.isSpeaking, let utterance { beginAgain(from: max(utterance.samples.count - Self.rate * 3 / 10, 0)) } else { utterance = nil }
    }

    private func beginAgain(from start: Int) {
        guard let old = utterance else { return }
        count += 1
        utterance = Utterance(id: count, samples: Array(old.samples[start...]), lastSound: old.lastSound)
    }

    public func reset() throws {
        if utterance != nil { send.yield(.nothing) }
        (utterance, recent) = (nil, [])
        tracker = SpeechTracker(frameMilliseconds: VoiceDetector.frameMilliseconds)
        newVoice = NewVoice()
        attend(attention)
        try detector.reset()
    }

    public func hear(_ frame: AudioEngine.Frame) throws {
        let change = tracker.add(try detector.probability(frame.samples)), isNewVoice = newVoice.add(frame.samples)
        guard utterance != nil else {
            recent += frame.samples
            if change == .started {
                count += 1
                utterance = Utterance(id: count, samples: recent, lastSound: frame.heard)
                recent = []
                send.yield(.started)
            } else if recent.count > Self.lead {
                recent.removeFirst(recent.count - Self.lead)
            }
            return
        }
        utterance!.samples += frame.samples
        let length = utterance!.samples.count
        if isNewVoice, length > Self.lead + Self.rate / 2 { utterance!.checks.add(voiceAt: length, from: length - Self.newVoiceLead) }
        if tracker.isSpeaking {
            utterance!.lastSound = frame.heard
            if utterance!.draftTurn == utterance!.turn, !utterance!.mustFinish { utterance!.turn += 1; utterance!.draft = nil }
            if let start = dueStart() { startLivePass(from: start) }
        }
        if utterance!.mustFinish || (!tracker.isSpeaking && tracker.silence >= Self.draftAfter) { startDraft() }
        finishIfDone()
    }

    public func settle() async {
        while let pass = passes.popLast() { await pass.value }
    }

    private func dueStart() -> Int? {
        guard let utterance, !utterance.isPassRunning else { return nil }
        let length = utterance.samples.count
        if attention != .asleep { return length - utterance.covered >= Self.interval ? 0 : nil }
        return length >= Self.longest ? 0 : self.utterance!.checks.next(at: length)
    }

    private func startLivePass(from start: Int) {
        guard let utterance else { return }
        if passes.count > 8 { passes.removeFirst(4) }
        let samples = utterance.samples, id = utterance.id
        self.utterance!.isPassRunning = true
        self.utterance!.covered = samples.count
        passes.append(Task {
            if start > 0 { return newVoicePassEnded(try? await call(in: samples, from: start), id) }
            livePassEnded(try? await transcriber.transcribe(samples), id, samples.count)
        })
    }

    private struct Call {
        let end: Int
        let phrase: [String]
        let request: [String]
    }

    private func call(in samples: [Float], from start: Int) async throws -> Call? {
        let heard = try await transcriber.transcribe(Array(samples[start...]))
        let called = wakePhrases().compactMap { phrase in phrase.request(in: heard.text, isUnfinished: true).map { (phrase, $0) } }
        guard let request = called.first?.1 else { return nil }
        let inContext = try await transcriber.text(Array(samples[max(start - Self.context, 0)...]))
        guard !called.contains(where: { $0.0.isQuoted(in: inContext) }) else { return nil }
        let words = LiveText(final: heard.text).settled, asked = LiveText(final: request).settled
        guard let last = heard.wordEnds.dropFirst(words.count - asked.count - 1).first else { return nil }
        return Call(end: min(start + Int(last * Double(Self.rate)), samples.count), phrase: words.dropLast(asked.count), request: asked)
    }

    private func newVoicePassEnded(_ call: Call?, _ id: Int) {
        guard utterance?.id == id else { return }
        utterance!.isPassRunning = false
        guard let call else { return }
        beginAgain(from: call.end)
        utterance!.before = call.phrase
        send.yield(.partial(LiveText(settled: call.phrase, changing: call.request)))
    }

    private func livePassEnded(_ transcript: Transcriber.Transcript?, _ id: Int, _ length: Int) {
        guard utterance?.id == id else { return }
        utterance!.isPassRunning = false
        guard let transcript else { return }
        utterance!.live.add(transcript.text)
        let live = utterance!.live
        if !live.isEmpty { send.yield(.partial(LiveText(settled: utterance!.before + live.settled, changing: live.changing))) }
        if length >= Self.longest { putAside(transcript, length) }
    }

    private func putAside(_ transcript: Transcriber.Transcript, _ length: Int) {
        let settled = utterance!.live.settled
        var cut = length - 2 * Self.rate
        if !settled.isEmpty, transcript.wordEnds.count >= settled.count {
            cut = min(Int(transcript.wordEnds[settled.count - 1] * Double(Self.rate)), length)
            utterance!.before += settled
        } else if attention != .asleep {
            utterance!.before += LiveText(final: transcript.text).settled
            cut = length
        }
        utterance!.samples.removeFirst(min(max(cut, 0), utterance!.samples.count))
        utterance!.checks.drop(first: max(cut, 0))
        utterance!.checks.add(voiceAt: Self.lead, from: 0)
        utterance!.live = LiveText()
        utterance!.covered = 0
        utterance!.turn += 1
        utterance!.draft = nil
    }

    private func startDraft() {
        guard let utterance, utterance.draftTurn != utterance.turn else { return }
        self.utterance!.draftTurn = utterance.turn
        if attention != .asleep { send.yield(.paused) }
        let samples = utterance.samples, id = utterance.id, turn = utterance.turn
        passes.append(Task {
            for attempt in 1...Retry.tries {
                do { return draftEnded(try await transcriber.text(samples), id, turn) } catch where attempt < Retry.tries {} catch { failed(error, id) }
            }
            draftEnded("", id, turn)
        })
    }

    private func failed(_ error: any Error, _ id: Int) {
        guard utterance?.id == id, utterance?.hasFailed == false, !Task.isCancelled else { return }
        utterance!.hasFailed = true
        send.yield(.failed(error.explained))
    }

    private func draftEnded(_ text: String, _ id: Int, _ turn: Int) {
        guard utterance?.id == id, utterance?.turn == turn else { return }
        utterance!.draft = text
        finishIfDone()
    }

    private func finishIfDone() {
        guard let utterance, let draft = utterance.draft else { return }
        let text = (utterance.before + LiveText(final: draft).settled).joined(separator: " ")
        if !utterance.mustFinish {
            guard !isKeptOpen, !tracker.isSpeaking, tracker.silence >= EndOfSpeech.pause(after: text, isCompleteCommand: isComplete(text)) else { return }
        }
        self.utterance = nil
        recent = []
        send.yield(Words.normalized(text).isEmpty ? .nothing : .finished(text, lastSound: utterance.lastSound))
    }
}
