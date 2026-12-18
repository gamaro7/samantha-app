import FluidAudio
import Foundation
import SamanthaCore

public actor KokoroVoice: Synthesizer {
    public static let sampleRate = 24_000.0
    private let manager: KokoroAneManager
    private var ready: Set<String> = []

    private init(_ manager: KokoroAneManager) { self.manager = manager }

    public static func load(voices: Set<String>) async throws -> KokoroVoice {
        let voice = KokoroVoice(try await ModelStore.loadKokoro(version: .v3, voices: voices.intersection(included)))
        for name in voices.sorted() { do { try await voice.prepare(name) } catch where !included.contains(name) {} }
        return voice
    }

    package static let included = ["af_aoede", "bm_lewis", "bm_george"]
    package static let warmUp = "Hello, I'm ready when you are."

    public func prepare(_ name: String) async throws {
        guard !ready.contains(name) else { return }
        for try await _ in speak(Self.warmUp, voice: name) {}
        ready.insert(name)
    }

    public nonisolated func speak(_ sentence: String, voice: String) -> AsyncThrowingStream<[Float], Error> { speak(sentence, voice: voice, speed: 1) }

    public nonisolated func speak(_ sentence: String, voice: String, speed: Float) -> AsyncThrowingStream<[Float], Error> {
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
