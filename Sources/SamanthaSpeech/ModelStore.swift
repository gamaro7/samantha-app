import CoreML
import FluidAudio
import Foundation

public enum ModelStore {
    public enum Failure: Error, Equatable {
        case diskFull(neededBytes: Int)
        case corrupt(String)
    }

    public struct Progress: Equatable, Sendable {
        public var done: Int
        public var total: Int
        public var hearing = 0

        public init(done: Int, total: Int, hearing: Int = 0) { (self.done, self.total, self.hearing) = (done, total, hearing) }
    }

    public static var root: URL {
        URL.applicationSupportDirectory.appending(path: "Samantha/Models", directoryHint: .isDirectory)
    }

    static let folders = [VoiceDetector.model, ModelFolder.parakeet, .pronunciation, .kokoro, .kokoroBase, .kokoroVocoder]

    package static let roomNeeded = 2_000_000_000

    public static func bytesMissing() -> Int { folders.flatMap { $0.missing(in: root) }.reduce(0) { $0 + $1.bytes } }

    public static func download(deep: Bool = false, progress: @escaping @Sendable (Progress) -> Void) async throws {
        try await download(folders, to: root, deep: deep, with: ModelDownload(), progress: progress)
    }

    package static func download(
        _ folders: [ModelFolder], to root: URL, deep: Bool, with downloader: ModelDownload, room: Int = roomNeeded,
        progress: @escaping @Sendable (Progress) -> Void
    ) async throws {
        let missing = folders.map { ($0, $0.missing(in: root, deep: deep)) }
        let total = missing.flatMap(\.1).reduce(0) { $0 + $1.bytes }
        let hearing = missing.filter { [VoiceDetector.model.name, ModelFolder.parakeet.name].contains($0.0.name) }.flatMap(\.1).reduce(0) { $0 + $1.bytes }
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
                    try await downloader.fetch(file, of: folder, to: root) { progress(Progress(done: before + $0, total: total, hearing: hearing)) }
                } catch let error where (error as? CocoaError)?.code == .fileWriteOutOfSpace || (error as? POSIXError)?.code == .ENOSPC {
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
