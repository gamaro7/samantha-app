import AVFoundation
import Foundation
import SamanthaSpeech

/// Spoken test audio, made once with voices no profile uses and then kept, so every run hears the same thing.
/// These are computer voices. A person's own voice is tested by hand.
enum Recordings {
    struct Item: Sendable {
        let text: String
        let voice: String
        var speed: Float = 1
        /// Background hiss this many decibels below the voice. Nil for none.
        var noise: Float?
    }

    /// American and British, women and men.
    static let voices = [
        "af_heart", "am_michael", "bf_emma", "am_puck", "af_bella", "bm_daniel", "af_sarah", "am_adam", "bf_isabella", "bm_fable",
    ]

    /// Voices that were never used while improving anything.
    static let freshVoices = [
        "af_nova", "am_eric", "bf_alice", "am_liam", "af_river", "bf_lily", "am_onyx", "af_sky", "am_fenrir", "af_kore",
    ]

    /// The voices built into macOS. A cross-check, because Kokoro slurs very short sentences. Not kept in the repo.
    static let macVoices = ["mac:Samantha", "mac:Daniel", "mac:Karen", "mac:Moira", "mac:Tessa", "mac:Rishi"]

    /// 16 kHz, cut right after the last sound.
    static func load(_ set: String, _ items: [Item]) async throws -> [[Float]] {
        let folder = URL.applicationSupportDirectory.appending(path: "Samantha/Bench/\(set)", directoryHint: .isDirectory)
        let files = items.indices.map { folder.appending(path: String(format: "%03d.wav", $0 + 1)) }
        let index = folder.appending(path: "items.txt")
        let description = items.map { "\($0)" }.joined(separator: "\n")
        if (try? String(contentsOf: index, encoding: .utf8)) != description {
            print("Recording \(items.count) sentences once, with Kokoro")
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let names = Set(items.map(\.voice).filter { !$0.hasPrefix("mac:") })
            let kokoro = names.isEmpty ? nil : try await KokoroVoice.load(voices: names)
            var hiss = Hiss()
            for (item, file) in zip(items, files) {
                var speech: [Float] = []
                if let kokoro {
                    for try await chunk in kokoro.speak(item.text, voice: item.voice, speed: item.speed) { speech += chunk }
                    speech = try Resampler(from: KokoroVoice.sampleRate, to: 16_000).convert(speech, isLast: true)
                } else {
                    let say = Process()
                    say.executableURL = URL(filePath: "/usr/bin/say")
                    say.arguments = ["-v", String(item.voice.dropFirst(4)), "-r", "\(Int(175 * item.speed))", "-o", file.path, "--data-format=LEI16@16000", item.text]
                    try say.run()
                    say.waitUntilExit()
                    speech = try read(file)
                }
                var samples = cutAfterLastSound(speech)
                if let noise = item.noise { hiss.add(to: &samples, decibelsBelow: noise) }
                try write(samples, to: file)
            }
            try description.write(to: index, atomically: true, encoding: .utf8)
        }
        return try files.map(read)
    }

    static func read(_ url: URL) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    }

    static func write(_ samples: [Float], to url: URL) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (i, sample) in samples.enumerated() { buffer.floatChannelData![0][i] = sample }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
        ]
        try AVAudioFile(forWriting: url, settings: settings).write(from: buffer)
    }

    /// The last 10 ms window louder than 1% of the peak counts as the end of speech.
    static func cutAfterLastSound(_ samples: [Float]) -> [Float] {
        let window = 160
        let peak = samples.reduce(0) { max($0, abs($1)) }
        var end = samples.count
        while end > window {
            let loudest = samples[(end - window)..<end].reduce(0) { max($0, abs($1)) }
            if loudest > peak * 0.01 { break }
            end -= window
        }
        return Array(samples[..<end])
    }

    /// Seconds until the first 10 ms window louder than 1% of the peak.
    static func firstSound(_ samples: [Float]) -> Double {
        let peak = samples.reduce(0) { max($0, abs($1)) }
        return Double((samples.firstIndex { abs($0) > peak * 0.01 } ?? 0) / 160) / 100
    }

    /// As a microphone would hear it: the voice fades into a quiet room, never into perfect silence.
    static func inRoom(_ samples: [Float], before: Double = 0, then after: Double) -> [Float] {
        let lead = [Float](repeating: 0, count: Int(before * 16_000))
        var audio = lead + samples + [Float](repeating: 0, count: Int(after * 16_000))
        let fade = min(160, samples.count)
        for i in 0..<fade { audio[lead.count + samples.count - 1 - i] *= Float(i) / Float(fade) }
        for i in audio.indices { audio[i] += Float.random(in: -0.001...0.001) }
        return audio
    }

    /// Random noise from a fixed seed, so a recording made again is the same.
    private struct Hiss {
        private var seed: UInt64 = 1
        mutating func add(to samples: inout [Float], decibelsBelow: Float) {
            let voice = (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot()
            let level = voice * pow(10, -decibelsBelow / 20) * 3.0.squareRoot().float
            for i in samples.indices {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                samples[i] += (Float(seed >> 40) / Float(1 << 23) - 1) * level
            }
        }
    }
}

extension Double { fileprivate var float: Float { Float(self) } }
