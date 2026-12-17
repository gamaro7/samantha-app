import FluidAudio
import Foundation
import SamanthaCore

/// Kokoro. Gives 24 kHz mono samples, a piece at a time.
public actor KokoroVoice {
    public static let sampleRate = 24_000.0
    private let manager: KokoroAneManager

    private init(_ manager: KokoroAneManager) { self.manager = manager }

    public static func load(voices: Set<String>) async throws -> KokoroVoice {
        let voice = KokoroVoice(try await ModelStore.loadKokoro(version: .v3, voices: voices))
        for name in voices.sorted() { for try await _ in voice.speak("Hello, I'm ready when you are.", voice: name) {} }
        return voice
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
