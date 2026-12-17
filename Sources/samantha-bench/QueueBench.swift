import Foundation
import SamanthaCore
import SamanthaSpeech

/// Her queue of sentences under skipping, pausing and changing devices at random moments. Nothing may be lost,
/// said twice or said out of order. No models: each sentence is three numbered pieces.
enum QueueBench {
    /// Plays a piece in about a millisecond. Can drop everything, as an audio engine does when the device changes.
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
                            // From 1, because 0 would be silence, and she leaves that out at the start.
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
            // A piece that was cut off is said again, so the same one may come twice in a row, but never an older one.
            let isOrdered = zip(heard, heard.dropFirst()).allSatisfy { $0 <= $1 }
            let lost = Set(all).subtracting(heard).count
            if !isOrdered || (skips == 0 && lost > 0) || lost > skips * 3 { broken += 1; if broken < 4 { print("  skips \(skips), heard \(heard.map(Int.init))") } }
        }
        report("Sentences are never lost, reordered or stuck", broken == 0 && stuck == 0, "\(rounds) rounds, \(broken) wrong, \(stuck) stuck")
    }
}
