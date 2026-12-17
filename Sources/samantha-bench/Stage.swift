import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaSpeech

/// The app's own listening, conversation and voice, with recorded audio in place of the microphone and a clock in
/// place of the loudspeaker.
struct Stage {
    static let frame = VoiceDetector.frameSamples

    let profiles: ProfileStore
    let listener: Listener
    let speaker: Speaker
    let output: SilentOutput
    let session: Session
    let notes = Notes()

    /// What happened, and when.
    actor Notes {
        var status: Session.Status?
        var commands: [InstantCommand] = []
        var heard: [(text: String, lastSound: ContinuousClock.Instant)] = []
        var changedProfile: ContinuousClock.Instant?
        func add(_ update: Session.Update) {
            guard case .status(let new) = update else { return }
            if let status, status.profile != new.profile { changedProfile = .now }
            status = new
        }
        func add(_ command: InstantCommand) { commands.append(command) }
        func add(_ event: HearingEvent) { if case .finished(let text, let last) = event { heard.append((text, last)) } }
        func clear() { (commands, heard, changedProfile) = ([], [], nil) }
    }

    /// Nothing on this Mac is touched.
    private struct NoHands: Hands {
        let notes: Notes
        func place() async -> String { Snapshot(app: "Notes", window: "Shopping").place }
        func look() async throws -> Snapshot { throw Problem("There is no screen here.") }
        func photograph() async throws -> Photograph { throw Problem("There is no screen here.") }
        func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome { await notes.add(command); return .done }
        func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome { .done }
    }

    static func store() throws -> ProfileStore {
        let places = [Bundle.main.resourceURL, URL(filePath: FileManager.default.currentDirectoryPath)].compactMap { $0 }
        guard let store = places.lazy.compactMap({ try? ProfileStore(builtIn: $0.appending(path: "Profiles")) }).first else {
            throw BenchError("The profiles are missing")
        }
        return store
    }

    init(brain: any Brain, voice: KokoroVoice? = nil) async throws {
        profiles = try Self.store()
        let all = profiles.profiles
        let kokoro = if let voice { voice } else { try await KokoroVoice.load(voices: Set(all.map(\.voice))) }
        listener = try await Listener.load { Session.isComplete($0, profiles: all) }
        output = SilentOutput()
        speaker = Speaker(output: output, voice: kokoro)
        session = Session(
            profiles: all, active: all[0], brain: brain, voice: speaker, ears: listener, hands: NoHands(notes: notes))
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

    /// Plays audio into her ears at the speed of speech. Returns when its first and last samples were heard.
    @discardableResult
    func hear(_ samples: [Float], silence seconds: Double = 0, until done: () async -> Bool = { false }) async throws
        -> (first: ContinuousClock.Instant, last: ContinuousClock.Instant) {
        let audio = Recordings.inRoom(samples, then: seconds)
        let start = ContinuousClock.now
        for (index, offset) in stride(from: 0, through: audio.count - Self.frame, by: Self.frame).enumerated() {
            // A frame exists only once its last sample has been heard.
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

/// Takes as long as a loudspeaker would, without a sound.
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
        // Silence at the start of a sentence isn't a sound yet, and neither is what she holds back.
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
