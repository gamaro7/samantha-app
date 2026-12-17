import FluidAudio
import Foundation

/// Parakeet. Takes 16 kHz mono samples.
public actor Transcriber {
    public struct Transcript: Sendable {
        public let text: String
        /// When each word of `text` ends, in seconds from the start.
        public let wordEnds: [Double]
    }

    private let manager: AsrManager
    private let layers: Int

    private init(manager: AsrManager, layers: Int) {
        self.manager = manager
        self.layers = layers
    }

    public static func load() async throws -> Transcriber {
        let manager = try await ModelStore.loadParakeet()
        let transcriber = Transcriber(manager: manager, layers: await manager.decoderLayerCount)
        // The first passes are slow, so have them happen before anyone speaks.
        for _ in 0..<3 { _ = try await transcriber.text([Float](repeating: 0, count: 32_000)) }
        return transcriber
    }

    public func text(_ samples: [Float]) async throws -> String { try await transcribe(samples).text }

    /// The whole of one utterance.
    public func transcribe(_ samples: [Float]) async throws -> Transcript {
        // Without quiet after the last word, Parakeet makes up an ending: "tablet" for "tab".
        let padded = samples + [Float](repeating: 0, count: 16_000)
        var state = TdtDecoderState.make(decoderLayers: layers)
        // Keeps English words from being written in Cyrillic.
        let result = try await manager.transcribe(padded, decoderState: &state, language: .english)
        return Transcript(text: result.text, wordEnds: buildWordTimings(from: result.tokenTimings ?? []).map(\.endTime))
    }
}
