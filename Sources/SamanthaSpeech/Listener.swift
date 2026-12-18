import Foundation
import SamanthaCore

public actor Listener: Ears {
    private static let rate = Int(AudioEngine.listeningRate)
    private static let lead = rate / 2
    private static let interval = rate / 4
    private static let longest = rate * 14
    private static let draftAfter = 96
    private static let wakeChecks = [0.5, 0.9, 1.4, 2.0].map { lead + Int($0 * Double(rate)) }

    public nonisolated let events: AsyncStream<HearingEvent>
    private let send: AsyncStream<HearingEvent>.Continuation

    private let detector: VoiceDetector
    private let transcriber: Transcriber
    private var isComplete: @Sendable (String) -> Bool

    private var attention = Attention.asleep
    private var tracker = SpeechTracker(frameMilliseconds: VoiceDetector.frameMilliseconds)
    private var recent: [Float] = []

    private struct Utterance {
        let id: Int
        var samples: [Float]
        var lastSound: ContinuousClock.Instant
        var before: [String] = []
        var live = LiveText()
        var covered = 0
        var isPassRunning = false
        var turn = 0
        var draftTurn = -1
        var draft: String?
        var mustFinish = false
    }
    private var utterance: Utterance?
    private var isKeptOpen = false
    private var count = 0
    private var passes: [Task<Void, Never>] = []

    public init(detector: sending VoiceDetector, transcriber: Transcriber, isComplete: @escaping @Sendable (String) -> Bool = { _ in false }) {
        self.detector = detector
        self.transcriber = transcriber
        self.isComplete = isComplete
        (events, send) = AsyncStream.makeStream()
    }

    public static func load(isComplete: @escaping @Sendable (String) -> Bool = { _ in false }) async throws -> Listener {
        Listener(detector: try await VoiceDetector.load(), transcriber: try await Transcriber.load(), isComplete: isComplete)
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
        guard let old = utterance else { return }
        utterance = nil
        guard tracker.isSpeaking else { return }
        count += 1
        utterance = Utterance(id: count, samples: Array(old.samples.suffix(Self.rate * 3 / 10)), lastSound: old.lastSound)
    }

    public func reset() throws {
        if utterance != nil { send.yield(.nothing) }
        (utterance, recent) = (nil, [])
        tracker = SpeechTracker(frameMilliseconds: VoiceDetector.frameMilliseconds)
        attend(attention)
        try detector.reset()
    }

    public func hear(_ frame: AudioEngine.Frame) throws {
        let change = tracker.add(try detector.probability(frame.samples))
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
        if tracker.isSpeaking {
            utterance!.lastSound = frame.heard
            if utterance!.draftTurn == utterance!.turn, !utterance!.mustFinish { utterance!.turn += 1; utterance!.draft = nil }
            if isLivePassDue { startLivePass() }
        }
        if utterance!.mustFinish || (!tracker.isSpeaking && tracker.silence >= Self.draftAfter) { startDraft() }
        finishIfDone()
    }

    public func settle() async {
        while let pass = passes.popLast() { await pass.value }
    }

    private var isLivePassDue: Bool {
        guard let utterance, !utterance.isPassRunning else { return false }
        let length = utterance.samples.count
        if attention == .asleep {
            return length >= Self.longest || Self.wakeChecks.contains { utterance.covered < $0 && length >= $0 }
        }
        return length - utterance.covered >= Self.interval
    }

    private func startLivePass() {
        guard let utterance else { return }
        if passes.count > 8 { passes.removeFirst(4) }
        let samples = utterance.samples, id = utterance.id
        self.utterance!.isPassRunning = true
        self.utterance!.covered = samples.count
        passes.append(Task {
            let transcript = try? await transcriber.transcribe(samples)
            livePassEnded(transcript, id, samples.count)
        })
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
            let text = (try? await transcriber.text(samples)) ?? ""
            draftEnded(text, id, turn)
        })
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
