import Foundation
import SamanthaCore
import SamanthaSpeech
import Synchronization

enum QueueBench {
    private actor Output: SpeechOutput {
        private var queue: [(piece: Float, played: @Sendable () -> Void)] = []
        private var clock: Task<Void, Never>?
        private var isHeld = false
        private(set) var heard: [Float] = []

        func play(_ samples: [Float], played: @escaping @Sendable () -> Void) async {
            await Task.yield()
            queue.append((samples[0], played))
            run()
        }
        func hold(_ on: Bool) { isHeld = on; if on { clock?.cancel(); clock = nil } else { run() } }
        func silence() { (queue, isHeld) = ([], false); clock?.cancel(); clock = nil }

        private func run() {
            guard clock == nil, !isHeld, !queue.isEmpty else { return }
            clock = Task {
                while let next = queue.first {
                    try? await Task.sleep(for: .microseconds(Int.random(in: 100...1_500)))
                    guard !Task.isCancelled else { return }
                    queue.removeFirst()
                    heard.append(next.piece)
                    next.played()
                }
                clock = nil
            }
        }
    }

    static func run() async throws {
        let rounds = 400, sentences = 6
        var broken = 0, stuck = 0
        for round in 0..<rounds {
            let output = Output()
            let speaker = Speaker(output: output) { sentence, _ in
                AsyncThrowingStream { continuation in
                    Task {
                        for piece in 0..<3 {
                            try? await Task.sleep(for: .microseconds(Int.random(in: 0...1_000)))
                            continuation.yield([Float(Int(sentence)! * 10 + piece + 1)])
                        }
                        continuation.finish()
                    }
                }
            }
            let ended = Task { for await event in speaker.events where event == .finished(count: sentences) { return true }; return false }
            for sentence in 0..<sentences { await speaker.say("\(sentence)", as: "") }
            var skips = 0
            for _ in 0..<4 {
                try await Task.sleep(for: .microseconds(Int.random(in: 0...4_000)))
                switch Int.random(in: 0...2) {
                case 0: await speaker.playAgain()
                case 1: await speaker.hold(true); try await Task.sleep(for: .microseconds(500)); await speaker.hold(false)
                default: if round % 2 == 0 { await speaker.skip(); skips += 1 }
                }
            }
            let limit = Task { try await Task.sleep(for: .seconds(2)); ended.cancel() }
            if await !ended.value { stuck += 1 }
            limit.cancel()
            let heard = await output.heard
            let all = (0..<sentences).flatMap { sentence in (0..<3).map { Float(sentence * 10 + $0 + 1) } }
            let isOrdered = zip(heard, heard.dropFirst()).allSatisfy { $0 <= $1 }
            let lost = Set(all).subtracting(heard).count
            if !isOrdered || (skips == 0 && lost > 0) || lost > skips * 3 { broken += 1; if broken < 4 { print("  skips \(skips), heard \(heard.map(Int.init))") } }
        }
        report("Sentences are never lost, reordered or stuck", broken == 0 && stuck == 0, "\(rounds) rounds, \(broken) wrong, \(stuck) stuck")
        try await failingVoices()
    }

    private actor Counter: SpeechOutput {
        private(set) var samples = 0
        func play(_ samples: [Float], played: @escaping @Sendable () -> Void) {
            self.samples += samples.count
            played()
        }
        func hold(_ on: Bool) {}
        func silence() {}
    }

    private final class Tries: Sendable {
        let count = Mutex(0)
        func next() -> Int { count.withLock { $0 += 1; return $0 } }
    }

    private static func failingVoices() async throws {
        let sentence = "Your train leaves at nine."
        func failing(after pieces: [[Float]]) -> Speaker.Synthesis {
            { _, _ in AsyncThrowingStream { for piece in pieces { $0.yield(piece) }; $0.finish(throwing: VoiceFailure("Kokoro broke")) } }
        }
        func say(_ speaker: Speaker) async -> [VoiceEvent] {
            await speaker.say(sentence, as: "")
            var events: [VoiceEvent] = []
            for await event in speaker.events { events.append(event); if case .finished = event { break } }
            return events
        }
        let half = Counter(), halfEvents = await say(Speaker(output: half, synthesis: failing(after: [[0.5, 0.5]])))
        report(
            "A sentence that breaks off isn't started again, and she says why",
            await half.samples == 2 && halfEvents == [.began(sentence), .failed("Kokoro broke"), .finished(count: 1)], "\(await half.samples) samples, \(halfEvents)")

        let tries = Tries(), flaky: Speaker.Synthesis = { _, _ in
            let first = tries.next() == 1
            return AsyncThrowingStream { if first { $0.finish(throwing: VoiceFailure("Kokoro hiccupped")) } else { $0.yield([0.5]); $0.finish() } }
        }
        let again = Counter(), againEvents = await say(Speaker(output: again, synthesis: flaky))
        report(
            "A sentence that fails once is spoken on the second try, with no error shown",
            await again.samples == 1 && againEvents == [.began(sentence), .finished(count: 1)], "\(await again.samples) samples, \(againEvents)")

        let mute = Counter(), muteEvents = await say(Speaker(output: mute, synthesis: failing(after: [])))
        report(
            "When Kokoro fails twice, she says so with its error, and no other voice speaks",
            await mute.samples == 0 && muteEvents == [.failed("Kokoro broke"), .finished(count: 1)], "\(await mute.samples) samples, \(muteEvents)")
    }
}
