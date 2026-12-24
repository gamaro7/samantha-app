import CoreML
import FluidAudio
import Foundation
import SamanthaCore

public enum ModelStore {
    public enum Failure: Error, Equatable { case diskFull(neededBytes: Int) }

    public struct Progress: Equatable, Sendable {
        public var done: Int
        public var total: Int
        public var hearing: Int

        public init(done: Int, total: Int, hearing: Int) { (self.done, self.total, self.hearing) = (done, total, hearing) }
    }

    static var root: URL {
        Samantha.folder.appending(path: "Models", directoryHint: .isDirectory)
    }

    package static let folders = [VoiceDetector.model, ModelFolder.parakeet, .pronunciation, .kokoro, .kokoroBase, .kokoroVocoder]
    package static let hearing = [VoiceDetector.model.name, ModelFolder.parakeet.name]

    package static let roomNeeded = 2_000_000_000

    public static func download(deep: Bool = false, progress: @escaping @Sendable (Progress) -> Void) async throws {
        try await download(folders, to: root, deep: deep, with: Download(), progress: progress)
    }

    package static func download(
        _ folders: [ModelFolder], to root: URL, deep: Bool, with downloader: Download, room: Int = roomNeeded,
        progress: @escaping @Sendable (Progress) -> Void
    ) async throws {
        let missing = folders.map { ($0, $0.missing(in: root, deep: deep)) }
        let total = missing.flatMap(\.1).reduce(0) { $0 + $1.bytes }
        let hearing = missing.filter { Self.hearing.contains($0.0.name) }.flatMap(\.1).reduce(0) { $0 + $1.bytes }
        guard total > 0 else { return }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let free = try root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage ?? .max
        guard free >= Int64(max(room, total)) else { throw Failure.diskFull(neededBytes: max(room, total)) }
        var done = 0
        for (folder, files) in missing {
            for file in files {
                let before = done
                progress(Progress(done: before, total: total, hearing: hearing))
                do {
                    try await downloader.fetch(
                        folder.source.appending(path: file.path), to: root.appending(path: folder.name).appending(path: file.path), bytes: file.bytes, sha256: file.sha256
                    ) { progress(Progress(done: before + $0, total: total, hearing: hearing)) }
                } catch let error where error.isDiskFull {
                    throw Failure.diskFull(neededBytes: max(room, total - before))
                }
                done += file.bytes
            }
        }
        progress(Progress(done: total, total: total, hearing: hearing))
    }

    private static let pinned: Void = {
        ModelRegistry.revisionOverrides = [
            "FluidInference/kokoro-82m-coreml": "2a6fab11d9a58509115c37b56a82a1b3357893b9",
        ]
    }()

    public static func loadParakeet(encoder: MLComputeUnits = .cpuAndNeuralEngine) async throws -> AsrManager {
        try await download { _ in }
        let models = try AsrModels.loadLocal(
            from: root.appending(path: ModelFolder.parakeet.name), version: .v3, encoderPrecision: .int8, encoderComputeUnits: encoder)
        let manager = AsrManager()
        try await manager.loadModels(models)
        return manager
    }

    public static func loadKokoro(version: KokoroAneVersion, voices: Set<String>) async throws -> KokoroAneManager {
        _ = pinned
        try await download { _ in }
        let manager = KokoroAneManager(defaultVoice: voices.sorted().first, directory: root, version: version)
        try await manager.initialize(preloadVoices: voices, prewarm: version == .v3 ? .stages : [])
        return manager
    }
}
