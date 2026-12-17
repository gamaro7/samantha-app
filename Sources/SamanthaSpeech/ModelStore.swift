import CoreML
import FluidAudio
import Foundation

/// Where the speech models live and which exact versions are used.
public enum ModelStore {
    /// `~/Library/Application Support/Samantha/Models`
    public static var root: URL {
        URL.applicationSupportDirectory.appending(path: "Samantha/Models", directoryHint: .isDirectory)
    }

    /// Commits on Hugging Face. The Kokoro v3 runtime pins and verifies its own files.
    static let revisions = [
        "FluidInference/parakeet-tdt-0.6b-v3-coreml": "7dd20fe6b1797d35f5e3307e8b1732d9a178edfe",
        "FluidInference/silero-vad-coreml": "b419383c55c110e2c9271fa6ee0ea83d03c70d96",
        "FluidInference/kokoro-82m-coreml": "2a6fab11d9a58509115c37b56a82a1b3357893b9",
    ]

    /// Set once, before any model is loaded.
    private static let pinned: Void = { ModelRegistry.revisionOverrides = revisions }()

    public static func loadParakeet(encoder: MLComputeUnits = .cpuAndNeuralEngine) async throws -> AsrManager {
        _ = pinned
        let models = try await AsrModels.downloadAndLoad(
            to: root.appending(path: "parakeet-tdt-0.6b-v3-coreml"),
            version: .v3, encoderPrecision: .int8, encoderComputeUnits: encoder)
        let manager = AsrManager()
        try await manager.loadModels(models)
        return manager
    }

    public static func loadKokoro(version: KokoroAneVersion, voices: Set<String>) async throws -> KokoroAneManager {
        _ = pinned
        let manager = KokoroAneManager(
            defaultVoice: voices.sorted().first, directory: root, version: version)
        try await manager.initialize(preloadVoices: voices, prewarm: version == .v3 ? .stages : [])
        return manager
    }
}
