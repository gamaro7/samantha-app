import FluidAudio
import Foundation

public actor Transcriber {
    public struct Transcript: Sendable {
        public let text: String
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
        for _ in 0..<3 { _ = try await transcriber.text([Float](repeating: 0, count: 32_000)) }
        return transcriber
    }

    public func text(_ samples: [Float]) async throws -> String { try await transcribe(samples).text }

    public func transcribe(_ samples: [Float]) async throws -> Transcript {
        let padded = samples + [Float](repeating: 0, count: 16_000)
        var state = TdtDecoderState.make(decoderLayers: layers)
        let result = try await manager.transcribe(padded, decoderState: &state, language: .english)
        return Transcript(text: result.text, wordEnds: buildWordTimings(from: result.tokenTimings ?? []).map(\.endTime))
    }
}
