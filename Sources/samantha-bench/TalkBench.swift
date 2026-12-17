import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSpeech

/// From the last sound of a question to the first sound of the answer. The question is fed in at the speed of
/// speech, through the same voice detection, transcription and voice the app uses.
enum TalkBench {
    static func run(_ options: Options) async throws {
        let connection = options.string("connection", "fake")
        let runs = options.int("runs", 3)
        let delay = options.int("delay", 600)
        let brain: any Brain
        let name: String
        switch connection {
        case "fake": (brain, name) = (FakeBrain(delay: .milliseconds(delay)), "fake AI, \(delay) ms")
        case "claude": (brain, name) = (try Connections.claude(options), "Claude \(options.string("model", "haiku"))")
        case "chatgpt":
            let (chatGPT, model) = try await Connections.chatGPT(options)
            (brain, name) = (chatGPT, "ChatGPT \(model)")
        default: throw BenchError("Use --connection fake, claude or chatgpt")
        }

        let questions = try await Questions.load()
        let profile = try Connections.samantha()
        let instructions = Instructions.text(for: profile)
        let transcriber = try await Transcriber.load()
        let voice = try await KokoroVoice.load(voices: [profile.voice])
        let detector = try await VoiceDetector.load()

        var total = Timings(), own = Timings(), ai = Timings(), noticed = Timings(), spoken = Timings()
        var short = 0, replies = 0, looks = 0, errors = 0, words = 0
        for run in 1...runs {
            for question in questions {
                // As in the app: the connection is warmed while the user is still speaking.
                let warming = Task { try await brain.prepare(instructions: instructions) }
                let heard = try await listen(question.samples, detector, transcriber)
                try await warming.value
                let place = Snapshot(app: "Notes", window: "Shopping").place
                let input = TurnInput(instructions: instructions, text: Snapshot.turn(heard.text, on: place))

                var reader = CommandStream()
                var sentences = 0, acted = false
                var sentenceReady: ContinuousClock.Instant?, firstSound: ContinuousClock.Instant?
                var speaking: Task<ContinuousClock.Instant?, Error>?
                func take(_ events: [CommandStream.Event]) {
                    for event in events {
                        switch event {
                        case .sentence(let sentence):
                            sentences += 1
                            guard speaking == nil else { continue }
                            sentenceReady = .now
                            speaking = Task {
                                for try await chunk in voice.speak(sentence, voice: profile.voice) where !chunk.isEmpty { return .now }
                                return nil
                            }
                        case .action(.say): break
                        case .action(.look): looks += 1
                        case .action, .refused: acted = true
                        }
                    }
                }
                let asked = ContinuousClock.now
                for try await case .text(let text) in brain.turn(input) { take(reader.add(text)) }
                take(reader.finish())
                firstSound = try await speaking?.value

                let expected = Words.normalized(question.text)
                errors += Words.errors(expected: expected, heard: Words.normalized(heard.text))
                words += expected.count
                replies += 1
                if sentences <= 2 && !acted { short += 1 }
                guard let sentenceReady, let firstSound else {
                    print("  no spoken answer to: \(question.text)")
                    continue
                }
                let wait = (firstSound - heard.lastSound).milliseconds, thinking = (sentenceReady - asked).milliseconds
                total.add(wait)
                ai.add(thinking)
                own.add(wait - thinking)
                noticed.add((asked - heard.lastSound).milliseconds)
                spoken.add((firstSound - sentenceReady).milliseconds)
            }
            print("  run \(run): \(total.summary)")
        }
        print("""
            \(name)
            Last sound to question sent   \(noticed.summary)
            AI, to its first sentence     \(ai.summary)
            First sentence to her voice   \(spoken.summary)
            """)
        print(String(format: "Words misheard: %.1f%% of %d", Double(errors) / Double(words) * 100, words))
        print("One or two sentences: \(short) of \(replies). Screenshots asked for: \(looks)")
        if connection != "fake" {
            let (typical, slow) = connection == "claude" ? (2_000.0, 3_000.0) : (3_000.0, 4_500.0)
            report("Reply heard, \(name), typical \(Int(typical)) and slow \(Int(slow)) ms",
                   total.typical <= typical && total.slowCase <= slow, total.summary)
        }
        report("Samantha's own share, typical 700 and slow 800 ms", own.typical <= 700 && own.slowCase <= 800, own.summary)
    }

    /// Plays a question into the pipeline in real time and waits until it is judged finished.
    private static func listen(
        _ samples: [Float], _ detector: VoiceDetector, _ transcriber: Transcriber
    ) async throws -> (text: String, lastSound: ContinuousClock.Instant) {
        let size = VoiceDetector.frameSamples
        let audio = samples + [Float](repeating: 0, count: 32_000)
        var tracker = SpeechTracker(frameMilliseconds: VoiceDetector.frameMilliseconds)
        try detector.reset()
        var draft: Task<String, Error>?
        var text: String?
        var hasSpoken = false
        let start = ContinuousClock.now
        for (index, offset) in stride(from: 0, to: audio.count - size, by: size).enumerated() {
            // A frame exists only once its last sample has been heard.
            try await Task.sleep(until: start + .milliseconds((index + 1) * VoiceDetector.frameMilliseconds), tolerance: .zero)
            let change = tracker.add(try detector.probability(Array(audio[offset..<offset + size])))
            if change == .started { hasSpoken = true }
            if tracker.isSpeaking {
                draft?.cancel()
                (draft, text) = (nil, nil)
            } else if hasSpoken {
                // Transcribe during the pause, so the words are ready when the pause has lasted long enough.
                if draft == nil, tracker.silence >= 96 {
                    let soFar = Array(audio[..<(offset + size)])
                    draft = Task { try await transcriber.text(soFar) }
                }
                if tracker.silence >= EndOfSpeech.afterSentence, let draft {
                    text = try await draft.value
                    if tracker.silence >= EndOfSpeech.pause(after: text ?? "", isCompleteCommand: false) { break }
                }
            }
        }
        draft?.cancel()
        let lastSound = start + .seconds(Double(samples.count) / 16_000)
        guard let text else { throw BenchError("Never heard the end of the question") }
        return (text, lastSound)
    }
}
