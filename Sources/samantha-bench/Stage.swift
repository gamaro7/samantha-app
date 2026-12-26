import Foundation
import SamanthaApp
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaSpeech

struct Stage {
    static let frame = VoiceDetector.frameSamples

    let profiles: ProfileStore
    let listener: Listener
    let speaker: Speaker
    let output: SilentOutput
    let session: Session
    let notes = Notes()

    actor Notes {
        var status: Session.Status?
        var heard: [String] = []
        var changedProfile: ContinuousClock.Instant?
        func add(_ update: Session.Update) {
            guard case .status(let new) = update else { return }
            if let status, status.profile != new.profile { changedProfile = .now }
            status = new
        }
        func add(_ event: HearingEvent) { if case .finished(let text, _) = event { heard.append(text) } }
        func clear() { (heard, changedProfile) = ([], nil) }
    }

    private struct NoHands: Hands {
        func place() async -> String { Snapshot(app: "Notes", window: "Shopping").place }
        func look() async throws -> Snapshot { throw Problem("There is no screen here.") }
        func photograph(longEdge: Int) async throws -> Photograph { throw Problem("There is no screen here.") }
        func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome { .done }
        func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome { .done }
    }

    static func store() throws -> ProfileStore {
        let places = [Bundle.main.resourceURL, URL(filePath: FileManager.default.currentDirectoryPath)].compactMap { $0 }
        guard let store = places.lazy.compactMap({ try? ProfileStore(builtIn: $0.appending(path: "Profiles")) }).first else {
            throw BenchError("The profiles are missing")
        }
        return store
    }

    @MainActor static func model() throws -> AppModel { AppModel(try store(), in: .temporaryDirectory.appending(path: "samantha bench \(UUID().uuidString)")) }

    static func listener(for profiles: [Profile]) async throws -> Listener {
        try await Listener.load(wakePhrases: { profiles.map(WakePhrase.init) }, isComplete: { Session.isComplete($0, profiles: profiles) })
    }

    init(brain: any Brain) async throws {
        profiles = try Self.store()
        let all = profiles.profiles
        let kokoro = try await KokoroVoice.load(voices: Set(all.map(\.voice)))
        listener = try await Self.listener(for: all)
        output = SilentOutput()
        speaker = Speaker(output: output, voice: .success(kokoro))
        session = Session(
            profiles: all, active: all[0], brain: brain, voice: speaker, ears: listener, hands: NoHands())
        Task { [session, notes] in for await update in session.updates { await notes.add(update) } }
        Task { [session, notes, listener] in
            for await event in listener.events { await notes.add(event); await session.heard(event) }
        }
        Task { [session, speaker] in
            for await event in speaker.events { await session.voice(event) }
        }
    }

    func clear() async {
        await notes.clear()
        await output.clear()
    }

    @discardableResult
    func hear(_ samples: [Float], silence seconds: Double = 0, until done: () async -> Bool = { false }) async throws
        -> (first: ContinuousClock.Instant, last: ContinuousClock.Instant) {
        let audio = Recordings.inRoom(samples, then: seconds)
        let start = ContinuousClock.now
        for (index, offset) in stride(from: 0, through: audio.count - Self.frame, by: Self.frame).enumerated() {
            let heard = start + .milliseconds((index + 1) * VoiceDetector.frameMilliseconds)
            try await Task.sleep(until: heard, tolerance: .zero)
            try await listener.hear(.init(samples: Array(audio[offset..<offset + Self.frame]), heard: heard))
            if offset >= samples.count, await done() { break }
        }
        return (start, start + .seconds(Double(samples.count) / 16_000))
    }

    func until(_ seconds: Double = 10, _ check: () async -> Bool) async -> Bool {
        let end = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < end {
            if await check() { return true }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return false
    }
}

actor Mute: Voice, SamanthaCore.Ears {
    private(set) var said: [String] = []
    nonisolated let events: AsyncStream<VoiceEvent>
    private let send: AsyncStream<VoiceEvent>.Continuation

    init() { (events, send) = AsyncStream.makeStream() }
    func say(_ sentence: String, as voice: String) {
        said.append(sentence)
        send.yield(.began(sentence))
        send.yield(.finished(count: said.count))
    }
    func skip() {}
    func stop() {}
    func hold(_ on: Bool) {}
    func attend(_ attention: Attention) {}
    func startOver() {}
    func finishNow() {}
}

actor SilentOutput: SpeechOutput {
    private var queue: [(samples: Int, lead: Int, played: @Sendable () -> Void)] = []
    private var clock: Task<Void, Never>?
    private(set) var firstSound: ContinuousClock.Instant?
    private(set) var heldAt: ContinuousClock.Instant?
    private(set) var silencedAt: ContinuousClock.Instant?
    private(set) var isHeld = false

    func play(_ samples: [Float], played: @escaping @Sendable () -> Void) {
        queue.append((samples.count, Silence.lead(samples), played))
        run()
    }

    func hold(_ on: Bool) {
        isHeld = on
        if on { heldAt = heldAt ?? .now; clock?.cancel(); clock = nil } else { run() }
    }

    func clear() { (firstSound, heldAt, silencedAt) = (nil, nil, nil) }

    func silence() {
        silencedAt = .now
        isHeld = false
        clock?.cancel()
        clock = nil
        queue = []
    }

    private func run() {
        guard !isHeld else { return }
        if firstSound == nil, let next = queue.first(where: { $0.lead < $0.samples }) {
            firstSound = .now + .seconds(Double(next.lead) / KokoroVoice.sampleRate)
        }
        guard clock == nil, !queue.isEmpty else { return }
        clock = Task {
            while let next = queue.first {
                try? await Task.sleep(for: .seconds(Double(next.samples) / KokoroVoice.sampleRate))
                guard !Task.isCancelled else { return }
                queue.removeFirst()
                next.played()
            }
            clock = nil
        }
    }
}
