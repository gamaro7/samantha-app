import FluidAudio
import Foundation
import SamanthaCore

/// Kokoro. Gives 24 kHz mono samples, a piece at a time.
public actor KokoroVoice {
    public static let sampleRate = 24_000.0
    private let manager: KokoroAneManager
    private var ready: Set<String> = []

    private init(_ manager: KokoroAneManager) { self.manager = manager }

    public static func load(voices: Set<String>) async throws -> KokoroVoice {
        let voice = KokoroVoice(try await ModelStore.loadKokoro(version: .v3, voices: voices.intersection(included)))
        // A voice the user chose may not be here yet. Without the internet the others still work.
        for name in voices.sorted() { do { try await voice.prepare(name) } catch where !included.contains(name) {} }
        return voice
    }

    /// The voices of the built-in profiles, which have to be here. Any other is fetched when it is first used.
    private static let included: Set<String> = ["af_aoede", "bm_lewis", "bm_george"]

    /// Makes sure this voice is here and ready to speak.
    public func prepare(_ name: String) async throws {
        guard !ready.contains(name) else { return }
        for try await _ in speak("Hello, I'm ready when you are.", voice: name) {}
        ready.insert(name)
    }

    /// The audio of one sentence. The first piece arrives as soon as it is made.
    public nonisolated func speak(_ sentence: String, voice: String, speed: Float = 1) -> AsyncThrowingStream<[Float], Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for piece in SpokenPieces.split(sentence) {
                        for try await chunk in manager.synthesizeStreaming(text: piece, voice: voice, speed: speed) {
                            try Task.checkCancellation()
                            continuation.yield(chunk.samples)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
