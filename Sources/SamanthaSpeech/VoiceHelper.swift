import Foundation
import SamanthaCore
import Synchronization
import os

public protocol Synthesizer: Sendable {
    func speak(_ sentence: String, voice: String) -> AsyncThrowingStream<[Float], Error>
}

enum Retry {
    static let tries = 2
}

public struct VoiceFailure: Error, Equatable, CustomStringConvertible {
    public let description: String

    public init(_ description: String) { self.description = description }

    public init(_ error: any Error) { self.init(error.explained) }

    static let stopped = VoiceFailure("The voice program stopped")
}

enum VoiceWire {
    struct Request: Codable, Sendable {
        var id: UInt32
        var text: String?
        var voice: String?
        var cancel: Bool?
    }

    struct Frame: Equatable, Sendable {
        let id: UInt32
        let count: Int32
        var samples: [Float] = []
        var problem = ""

        static func failed(_ id: UInt32, _ problem: String) -> Frame { Frame(id: id, count: -1 - Int32(problem.utf8.count), problem: problem) }
    }

    static let ready: UInt32 = 0
    static let ended: Int32 = 0

    static func encode(_ frame: Frame) -> Data {
        var data = Data(capacity: 8 + frame.samples.count * 4 + frame.problem.utf8.count)
        withUnsafeBytes(of: frame.id.littleEndian) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: frame.count.littleEndian) { data.append(contentsOf: $0) }
        for sample in frame.samples { withUnsafeBytes(of: sample.bitPattern.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: frame.problem.utf8)
        return data
    }

    struct Reader {
        private var buffer = Data()

        mutating func add(_ data: Data) -> [Frame] {
            buffer.append(data)
            var frames: [Frame] = []
            var start = 0
            while buffer.count - start >= 8 {
                let id = UInt32(littleEndian: word(at: start)), count = Int32(bitPattern: UInt32(littleEndian: word(at: start + 4)))
                let length = 8 + (count < 0 ? Int(-1 - count) : Int(count) * 4)
                guard buffer.count - start >= length else { break }
                if count < 0 {
                    frames.append(.failed(id, String(decoding: buffer.subdata(in: (start + 8)..<(start + length)), as: UTF8.self)))
                } else {
                    let samples = (0..<Int(count)).map { Float(bitPattern: UInt32(littleEndian: word(at: start + 8 + $0 * 4))) }
                    frames.append(Frame(id: id, count: count, samples: samples))
                }
                start += length
            }
            buffer = Data(buffer.dropFirst(start))
            return frames
        }

        private func word(at offset: Int) -> UInt32 {
            buffer.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
        }
    }
}

public enum VoiceServer {
    private actor Output {
        func send(_ frame: VoiceWire.Frame) { try? FileHandle.standardOutput.write(contentsOf: VoiceWire.encode(frame)) }
    }

    private actor Work {
        private var tasks: [UInt32: Task<Void, Never>] = [:]
        func start(_ id: UInt32, _ job: @escaping @Sendable () async -> Void) { tasks[id] = Task { await job(); self.finished(id) } }
        func cancel(_ id: UInt32) { tasks.removeValue(forKey: id)?.cancel() }
        private func finished(_ id: UInt32) { tasks[id] = nil }
    }

    public static func run(voices: Set<String>) async -> Never {
        signal(SIGPIPE, SIG_IGN)
        let output = Output(), work = Work(), decoder = JSONDecoder()
        let voice: KokoroVoice
        do { voice = try await KokoroVoice.load(voices: voices) } catch {
            await output.send(.failed(VoiceWire.ready, VoiceFailure(error).description))
            exit(3)
        }
        await output.send(.init(id: VoiceWire.ready, count: VoiceWire.ended))
        do {
            for try await line in FileHandle.standardInput.bytes.lines {
                guard let request = try? decoder.decode(VoiceWire.Request.self, from: Data(line.utf8)) else { continue }
                if request.cancel == true {
                    await work.cancel(request.id)
                    continue
                }
                guard let text = request.text, let name = request.voice else { continue }
                await work.start(request.id) {
                    do {
                        for try await samples in voice.speak(text, voice: name) {
                            await output.send(.init(id: request.id, count: Int32(samples.count), samples: samples))
                        }
                        await output.send(.init(id: request.id, count: VoiceWire.ended))
                    } catch {
                        if !Task.isCancelled { await output.send(.failed(request.id, VoiceFailure(error).description)) }
                    }
                }
            }
        } catch {}
        exit(0)
    }
}

private let voiceLog = Logger.samantha("voice")

public actor VoiceHelper: Synthesizer {
    public static let executable = "samantha-voice"

    private let program: URL
    private let voices: Set<String>
    private let counter = Mutex<UInt32>(0)
    private var input: FileHandle?
    private var generation = 0
    private var isReady = false
    private var reader = VoiceWire.Reader()
    private var streams: [UInt32: AsyncThrowingStream<[Float], Error>.Continuation] = [:]
    private var dropped: Set<UInt32> = []
    private var waiting: CheckedContinuation<Void, Error>?
    private var starts: [ContinuousClock.Instant] = []
    private let encoder = JSONEncoder()
    private(set) var restarts = 0
    private var isRestarting = false
    private var held: [Asked] = []

    private struct Asked {
        let id: UInt32, sentence: String, voice: String
        let stream: AsyncThrowingStream<[Float], Error>.Continuation
    }

    init(program: URL, voices: Set<String>) { (self.program, self.voices) = (program, voices) }

    public static func start(voices: Set<String>, program: URL? = Bundle.main.url(forAuxiliaryExecutable: VoiceHelper.executable)) async throws -> VoiceHelper {
        guard let program else { throw VoiceFailure("The voice program isn’t in the app") }
        let helper = VoiceHelper(program: program, voices: voices)
        try await helper.load()
        return helper
    }

    private func load() async throws {
        var attempt = 0
        while true {
            attempt += 1
            do { return try await launch() } catch where attempt < Retry.tries {}
        }
    }

    private func launch() async throws {
        signal(SIGPIPE, SIG_IGN)
        generation += 1
        let generation = generation
        let process = Process(), toHelper = Pipe(), fromHelper = Pipe()
        process.executableURL = program
        process.arguments = voices.sorted()
        (process.standardInput, process.standardOutput, process.standardError) = (toHelper, fromHelper, FileHandle.nullDevice)
        let (chunks, feed) = AsyncStream.makeStream(of: Data.self)
        fromHelper.fileHandleForReading.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                feed.finish()
            } else {
                feed.yield(chunk)
            }
        }
        let reading = Task {
            for await chunk in chunks { self.received(chunk, generation) }
            withExtendedLifetime(fromHelper) {}
        }
        process.terminationHandler = { _ in Task { await reading.value; await self.ended(generation) } }
        (input, reader, isReady) = (toHelper.fileHandleForWriting, VoiceWire.Reader(), false)
        try process.run()
        try await withCheckedThrowingContinuation { waiting = $0 }
    }

    private func received(_ chunk: Data, _ from: Int) {
        guard from == generation else { return }
        for frame in reader.add(chunk) {
            if frame.id == VoiceWire.ready {
                isReady = frame.count == VoiceWire.ended
                guard isReady else {
                    generation += 1
                    waiting?.resume(throwing: VoiceFailure(frame.problem))
                    return waiting = nil
                }
                starts.append(.now)
                waiting?.resume()
                waiting = nil
                continue
            }
            guard let stream = streams[frame.id] else { continue }
            if frame.count > 0 { stream.yield(frame.samples); continue }
            stream.finish(throwing: frame.count < 0 ? VoiceFailure(frame.problem) : nil)
            streams[frame.id] = nil
        }
    }

    private func ended(_ which: Int) {
        guard which == generation else { return }
        (isReady, input) = (false, nil)
        for stream in streams.values { stream.finish(throwing: VoiceFailure.stopped) }
        streams = [:]
        if let starting = waiting {
            waiting = nil
            return starting.resume(throwing: VoiceFailure.stopped)
        }
        restart()
    }

    private func restart() {
        starts = starts.filter { .now - $0 < .seconds(60) }
        guard starts.count < 3 else { return failHeld(VoiceFailure("The voice program stopped \(starts.count) times in a minute")) }
        restarts += 1
        isRestarting = true
        voiceLog.notice("The voice stopped, restarting it")
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            await self.relaunch()
        }
    }

    private func relaunch() async {
        do { try await load() } catch { return failHeld(VoiceFailure(error)) }
        for one in takeHeld() { begin(one.id, one.sentence, one.voice, one.stream) }
    }

    private func failHeld(_ why: VoiceFailure) {
        voiceLog.error("The voice didn’t restart: \(why.description, privacy: .public)")
        for one in takeHeld() { one.stream.finish(throwing: why) }
    }

    private func takeHeld() -> [Asked] {
        defer { (isRestarting, held) = (false, []) }
        return held
    }

    public nonisolated func speak(_ sentence: String, voice: String) -> AsyncThrowingStream<[Float], Error> {
        let id = counter.withLock { count in
            count += 1
            return count
        }
        return AsyncThrowingStream { continuation in
            Task { await self.begin(id, sentence, voice, continuation) }
            continuation.onTermination = { reason in
                if case .cancelled = reason { Task { await self.cancel(id) } }
            }
        }
    }

    public func prepare(_ voice: String) async throws {
        for try await _ in speak(KokoroVoice.warmUp, voice: voice) {}
    }

    private func begin(_ id: UInt32, _ sentence: String, _ voice: String, _ stream: AsyncThrowingStream<[Float], Error>.Continuation) {
        guard dropped.remove(id) == nil else { return }
        guard isReady else {
            held.append(Asked(id: id, sentence: sentence, voice: voice, stream: stream))
            if !isRestarting { restart() }
            return
        }
        guard let input, let line = try? encoder.encode(VoiceWire.Request(id: id, text: sentence, voice: voice)) else {
            return stream.finish(throwing: VoiceFailure.stopped)
        }
        streams[id] = stream
        do {
            try input.write(contentsOf: line + Data("\n".utf8))
        } catch {
            streams[id] = nil
            stream.finish(throwing: VoiceFailure("The voice program stopped: \(error.localizedDescription)"))
        }
    }

    private func cancel(_ id: UInt32) {
        if let index = held.firstIndex(where: { $0.id == id }) {
            held.remove(at: index)
            return
        }
        guard streams.removeValue(forKey: id) != nil else {
            dropped.insert(id)
            return
        }
        guard let input, let line = try? encoder.encode(VoiceWire.Request(id: id, cancel: true)) else { return }
        try? input.write(contentsOf: line + Data("\n".utf8))
    }
}
