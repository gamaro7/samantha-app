import Accelerate
import AVFoundation
import Foundation
import SamanthaCore
import SamanthaSpeech

enum Recordings {
    struct Item: Sendable {
        let text: String
        let voice: String
        var speed: Float = 1
        var noise: Float?
    }

    static let voices = [
        "af_heart", "am_michael", "bf_emma", "am_puck", "af_bella", "bm_daniel", "af_sarah", "am_adam", "bf_isabella", "bm_fable",
    ]

    static let freshVoices = [
        "af_nova", "am_eric", "bf_alice", "am_liam", "af_river", "bf_lily", "am_onyx", "af_sky", "am_fenrir", "af_kore",
    ]

    static let macVoices = ["mac:Samantha", "mac:Daniel", "mac:Karen", "mac:Moira", "mac:Tessa", "mac:Rishi"]

    static let accentVoices = [
        "mac:Joana", "mac:Luciana", "mac:Mónica", "mac:Paulina", "mac:Thomas", "mac:Anna", "mac:Alice", "mac:Zosia", "mac:Milena", "mac:Lekha",
    ]

    static let moreAccentVoices = [
        "mac:Xander", "mac:Yelda", "mac:Ioana", "mac:Sara", "mac:Satu", "mac:Tünde", "mac:Kyoko", "mac:Damayanti", "mac:Jacques", "mac:Montse",
    ]

    static func load(_ set: String, _ items: [Item]) async throws -> [[Float]] {
        let folder = Samantha.folder.appending(path: "Bench/\(set)", directoryHint: .isDirectory)
        let files = items.indices.map { folder.appending(path: String(format: "%03d.wav", $0 + 1)) }
        let index = folder.appending(path: "items.txt")
        let description = items.map { "\($0)" }.joined(separator: "\n")
        if (try? String(contentsOf: index, encoding: .utf8)) != description {
            print("Recording \(items.count) sentences once")
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let names = Set(items.map(\.voice).filter { !$0.hasPrefix("mac:") })
            let kokoro = names.isEmpty ? nil : try await KokoroVoice.load(voices: names)
            var hiss = Hiss()
            for (item, file) in zip(items, files) {
                var speech: [Float] = []
                if let kokoro, !item.voice.hasPrefix("mac:") {
                    for try await chunk in kokoro.speak(item.text, voice: item.voice, speed: item.speed) { speech += chunk }
                    speech = try Resampler(from: KokoroVoice.sampleRate, to: 16_000).convert(speech, isLast: true)
                } else {
                    speech = try say(item.text, String(item.voice.dropFirst(4)), speed: item.speed, to: file)
                }
                var samples = cutAfterLastSound(speech)
                if let noise = item.noise { hiss.add(to: &samples, decibelsBelow: noise) }
                try write(samples, rate: 16_000, to: file)
            }
            try description.write(to: index, atomically: true, encoding: .utf8)
        }
        return try files.map { try read($0) }
    }

    static func say(_ text: String, _ voice: String, speed: Float = 1, to file: URL) throws -> [Float] {
        let say = Process()
        say.executableURL = URL(filePath: "/usr/bin/say")
        say.arguments = ["-v", voice, "-r", "\(Int(175 * speed))", "-o", file.path, "--data-format=LEI16@16000", text]
        try say.run()
        say.waitUntilExit()
        return try read(file)
    }

    static func read(_ url: URL, rate: Double = 16_000) throws -> [Float] {
        let file = try AVAudioFile(forReading: url)
        guard file.processingFormat.sampleRate == rate, file.processingFormat.channelCount == 1,
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        else { throw BenchError("Unexpected audio format in \(url.lastPathComponent)") }
        try file.read(into: buffer)
        return buffer.samples
    }

    static func write(_ samples: [Float], rate: Double, to url: URL, times: Int = 1) throws {
        let buffer = AVAudioPCMBuffer.mono(samples, AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!)
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        for _ in 0..<times { try file.write(from: buffer) }
    }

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

    static func firstSound(_ samples: [Float], above level: Float = 0.01) -> Double {
        let peak = samples.reduce(0) { max($0, abs($1)) }
        return Double((samples.firstIndex { abs($0) > peak * level } ?? 0) / 160) / 100
    }

    static func inRoom(_ samples: [Float], before: Double = 0, then after: Double) -> [Float] {
        let lead = [Float](repeating: 0, count: Int(before * 16_000))
        var audio = lead + samples + [Float](repeating: 0, count: Int(after * 16_000))
        let fade = min(160, samples.count)
        for i in 0..<fade { audio[lead.count + samples.count - 1 - i] *= Float(i) / Float(fade) }
        for i in audio.indices { audio[i] += Float.random(in: -0.001...0.001) }
        return audio
    }

    static func acrossTheRoom(_ samples: [Float]) -> [Float] {
        var seed: UInt64 = 7
        let length = 8_000
        var echo = (0..<length).map { i -> Float in
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return (Float(seed >> 40) / Float(1 << 23) - 1) * 0.07 * exp(-6.9 * Float(i) / Float(length))
        }
        echo[0] = 1
        let padded = [Float](repeating: 0, count: length - 1) + samples
        var heard = [Float](repeating: 0, count: samples.count)
        echo.withUnsafeBufferPointer { kernel in
            vDSP_conv(padded, 1, kernel.baseAddress! + length - 1, -1, &heard, 1, vDSP_Length(samples.count), vDSP_Length(length))
        }
        return heard.map { $0 * 0.1 }
    }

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
