import AVFoundation
import Foundation
import SamanthaSpeech

/// Thirty spoken questions for the conversation tests. Made once with voices no profile uses, then kept, so every
/// run hears the same audio.
enum Questions {
    struct Question: Sendable {
        let text: String
        /// 16 kHz, cut right after the last sound.
        let samples: [Float]
    }

    static let texts = [
        "What's the capital of Australia?",
        "How long should I boil an egg if I like it soft?",
        "Who wrote Pride and Prejudice?",
        "What's a good name for a goldfish?",
        "Why is the sky blue?",
        "How many minutes are there in a day?",
        "What should I cook tonight with eggs and potatoes?",
        "Is it better to run in the morning or in the evening?",
        "What's the difference between a crocodile and an alligator?",
        "Can you give me a word that means very tired?",
        "What year did people first land on the moon?",
        "I can't decide between tea and coffee. What do you think?",
        "How do you say thank you in Japanese?",
        "What's seventeen times six?",
        "Why do cats purr?",
        "What's a polite way to say no to a meeting?",
        "How far away is the sun?",
        "Who painted the Mona Lisa?",
        "I'm feeling a bit nervous about a presentation tomorrow.",
        "What's the tallest mountain in Europe?",
        "How much water should I drink in a day?",
        "What's a good film for a rainy evening?",
        "Why do leaves change colour in autumn?",
        "What does the word serendipity mean?",
        "How many strings does a violin have?",
        "Tell me something interesting about octopuses.",
        "What's the best way to remember people's names?",
        "Is a tomato a fruit or a vegetable?",
        "How long does it take to learn to play the guitar?",
        "What should I do with bananas that are going brown?",
    ]

    private static let voices = ["af_heart", "am_michael", "bf_emma", "am_puck"]

    static var folder: URL {
        URL.applicationSupportDirectory.appending(path: "Samantha/Bench/questions", directoryHint: .isDirectory)
    }

    static func load() async throws -> [Question] {
        let names = texts.indices.map { String(format: "%02d.wav", $0 + 1) }
        if !names.allSatisfy({ FileManager.default.fileExists(atPath: folder.appending(path: $0).path) }) {
            try await record(names)
        }
        return try zip(texts, names).map { text, name in
            let file = try AVAudioFile(forReading: folder.appending(path: name))
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
            try file.read(into: buffer)
            return Question(text: text, samples: Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength))))
        }
    }

    private static func record(_ names: [String]) async throws {
        print("Recording the questions once, with Kokoro")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let kokoro = try await KokoroVoice.load(voices: Set(voices))
        for (index, name) in names.enumerated() {
            var speech: [Float] = []
            for try await chunk in kokoro.speak(texts[index], voice: voices[index % voices.count]) { speech += chunk }
            let samples = cutAfterLastSound(try Resampler(from: KokoroVoice.sampleRate, to: 16_000).convert(speech, isLast: true))
            let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
            buffer.frameLength = AVAudioFrameCount(samples.count)
            for (i, sample) in samples.enumerated() { buffer.floatChannelData![0][i] = sample }
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
            ]
            try AVAudioFile(forWriting: folder.appending(path: name), settings: settings).write(from: buffer)
        }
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
}
