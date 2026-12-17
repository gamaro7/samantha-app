import FluidAudio
import Foundation

/// Parakeet. Takes 16 kHz mono samples.
public actor Transcriber {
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

    /// The whole of one utterance.
    public func text(_ samples: [Float]) async throws -> String {
        // Parakeet refuses very short audio. Silence at the end doesn't change the words.
        var padded = samples
        if padded.count < 16_000 { padded += [Float](repeating: 0, count: 16_000 - padded.count) }
        var state = TdtDecoderState.make(decoderLayers: layers)
        return try await manager.transcribe(padded, decoderState: &state).text
    }
}
