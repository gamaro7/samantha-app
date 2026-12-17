import CoreML
import Foundation

/// Silero voice detection, one probability per 32 ms. The speech library only offers it in steps of 256 ms, too
/// coarse to notice a 200 ms pause, so this runs the library's 32 ms model directly.
public final class VoiceDetector {
    public static let frameSamples = 512
    public static let frameMilliseconds = 32
    private static let contextSamples = 64

    static let model = ModelFolder(
        name: "silero-vad-unified-v6.0.0.mlmodelc",
        source: URL(string: "https://huggingface.co/FluidInference/silero-vad-coreml/resolve/b419383c55c110e2c9271fa6ee0ea83d03c70d96/silero-vad-unified-v6.0.0.mlmodelc")!,
        files: [
            ModelFile(path: "analytics/coremldata.bin", bytes: 243, sha256: "2141be60ea0adf7acb1232fbcfaffb2be308ae02e6672d3762aedf36611ea9fd"),
            ModelFile(path: "coremldata.bin", bytes: 593, sha256: "f460dcdf796b19c04bc38ab6e69601831f634e5e74d499487f0c8fe17ca12f0f"),
            ModelFile(path: "metadata.json", bytes: 3_232, sha256: "282b1b788b5d4d66d6a70d468464a7ada71d2469a8705526b741fd9ab841295a"),
            ModelFile(path: "model.mil", bytes: 25_126, sha256: "79eea23c368f3e7edf85af798a953f5b0910e4b08ff48e55fff8545dd05fd047"),
            ModelFile(path: "weights/weight.bin", bytes: 882_304, sha256: "853cf34740d3f5061f977ebe2976f7c921b064261c9c4753b3a1196f2dba42b4"),
        ])

    private let network: MLModel
    private let audio: MLMultiArray
    private var hidden: MLMultiArray
    private var cell: MLMultiArray

    private init(_ network: MLModel) throws {
        self.network = network
        audio = try Self.zeros(Self.contextSamples + Self.frameSamples)
        hidden = try Self.zeros(128)
        cell = try Self.zeros(128)
    }

    public static func load() async throws -> sending VoiceDetector {
        let folder = try await model.ensure(in: ModelStore.root)
        let configuration = MLModelConfiguration()
        // Tiny and constant, so the CPU is quicker than handing each frame to the Neural Engine.
        configuration.computeUnits = .cpuOnly
        return try VoiceDetector(MLModel(contentsOf: folder, configuration: configuration))
    }

    /// The chance that a frame of 512 samples at 16 kHz holds speech, from 0 to 1.
    public func probability(_ frame: [Float]) throws -> Float {
        precondition(frame.count == Self.frameSamples)
        audio.withUnsafeMutableBufferPointer(ofType: Float.self) { buffer, _ in
            for i in 0..<Self.contextSamples { buffer[i] = buffer[Self.frameSamples + i] }
            for (i, sample) in frame.enumerated() { buffer[Self.contextSamples + i] = sample }
        }
        let output = try network.prediction(from: MLDictionaryFeatureProvider(dictionary: [
            "audio_input": audio, "hidden_state": hidden, "cell_state": cell,
        ]))
        guard let chance = output.featureValue(for: "vad_output")?.multiArrayValue,
            let newHidden = output.featureValue(for: "new_hidden_state")?.multiArrayValue,
            let newCell = output.featureValue(for: "new_cell_state")?.multiArrayValue
        else { throw CocoaError(.coderValueNotFound) }
        (hidden, cell) = (newHidden, newCell)
        return chance[0].floatValue
    }

    /// Forgets what came before, for a new stretch of audio.
    public func reset() throws {
        hidden = try Self.zeros(128)
        cell = try Self.zeros(128)
        audio.withUnsafeMutableBufferPointer(ofType: Float.self) { buffer, _ in buffer.update(repeating: 0) }
    }

    private static func zeros(_ count: Int) throws -> MLMultiArray {
        let array = try MLMultiArray(shape: [1, NSNumber(value: count)], dataType: .float32)
        array.withUnsafeMutableBufferPointer(ofType: Float.self) { buffer, _ in buffer.update(repeating: 0) }
        return array
    }
}
