import AVFoundation
import Foundation
import SamanthaCore
import SamanthaSpeech

/// Can the user interrupt her while she talks over music, without her hearing herself? Needs a person for the first
/// part and a quiet room for the second. Uses whichever devices are chosen in System Settings.
@MainActor
enum EchoBench {
    static func run(_ options: Options, show: @escaping @MainActor (String, String) -> Void) async throws {
        let cues = options.int("cues", 20), minutes = options.int("minutes", 10)
        let label = options.string("device", "speakers")
        guard await AudioEngine.askForMicrophone() else { throw BenchError("The microphone isn't allowed yet") }
        show("Loading the voice…", "")
        let profile = try Stage.store().profiles[0]
        let voice = try await KokoroVoice.load(voices: [profile.voice])
        let transcriber = try await Transcriber.load()
        let audio = AudioEngine()
        try await audio.start(listening: true, cancelEcho: options.string("cancel", "on") == "on")
        print("Device: \(label). \(await audio.inputDescription)")

        let music = try Music.start()
        defer { music.terminate() }
        let speech = SpeechLog()
        let talking = Task { try await talk(voice, profile.voice, audio, speech) }
        defer { talking.cancel() }
        let ears = Ears()
        let listening = Task.detached { try await listen(audio.frames, transcriber, speech, ears) }
        defer { listening.cancel() }

        show("Wait…", "She will talk over music. When the screen says so, say \"Samantha, stop\" in your normal voice.")
        try await Task.sleep(for: .seconds(8))
        // Her first words are when echo cancellation is still settling, so count them, but apart.
        let settling = await ears.take()
        print("While settling: \(settling.count) triggers")

        var caught = 0, reaction = Timings(), between: [Ears.Trigger] = []
        for cue in stride(from: 1, through: cues, by: 1) {
            try await Task.sleep(for: .milliseconds(Int.random(in: 2_500...4_500)))
            between += await ears.take()
            let start = ContinuousClock.now
            show("Say: \"Samantha, stop\"", "\(cue) of \(cues)")
            try await Task.sleep(for: .milliseconds(3_000))
            show("…", "\(cue) of \(cues)")
            try await Task.sleep(for: .milliseconds(800))
            let heard = (await ears.take()).filter { !$0.isEcho }
            if let first = heard.first {
                caught += 1
                reaction.add((first.at - start).milliseconds)
            }
            print("  \(cue): \(heard.first.map { "heard \"\($0.text)\"" } ?? "missed")")
        }
        if cues > 0 {
            report("Echo, \(label): at least 19 of 20 interruptions caught", Double(caught) >= Double(cues) * 0.95, "\(caught) of \(cues)")
            print("From the prompt to noticing, your reaction included: \(reaction.summary)")
            print("Triggers between prompts: \(describe(between))")
        }

        if minutes > 0 {
            show("Thank you. Now please stay quiet.", "\(minutes) minutes of her talking over music. You can leave the room.")
            try await Task.sleep(for: .seconds(3))
            _ = await ears.take()
            try await Task.sleep(for: .seconds(minutes * 60))
            let triggers = await ears.take()
            for trigger in triggers { print("  trigger: \"\(trigger.text)\"\(trigger.isEcho ? ", recognised as her own voice" : "")") }
            report("Echo, \(label): no self-triggering in \(minutes) min", triggers.allSatisfy(\.isEcho), describe(triggers))
        }
        await audio.stop()
        show("Done", "You can close this window.")
    }

    private static func describe(_ triggers: [Ears.Trigger]) -> String {
        "\(triggers.count) sounds taken for speech, \(triggers.count { !$0.isEcho }) left after the echo check"
    }

    /// Keeps her talking, a few seconds ahead of what is playing.
    private static func talk(_ voice: KokoroVoice, _ name: String, _ audio: AudioEngine, _ log: SpeechLog) async throws {
        var ends = ContinuousClock.now
        for index in 0... {
            let sentence = Sentences.all[index % Sentences.all.count]
            var samples: [Float] = []
            for try await chunk in voice.speak(sentence, voice: name) { samples += chunk }
            await audio.play(samples) {}
            await log.add(sentence)
            ends = max(ends, .now) + .seconds(Double(samples.count) / KokoroVoice.sampleRate)
            let ahead = ends - .now - .seconds(2)
            if ahead > .zero { try await Task.sleep(for: ahead) }
        }
    }

    private nonisolated static func listen(
        _ frames: AsyncStream<AudioEngine.Frame>, _ transcriber: Transcriber, _ speech: SpeechLog, _ ears: Ears
    ) async throws {
        let detector = try await VoiceDetector.load()
        var tracker = SpeechTracker(frameMilliseconds: VoiceDetector.frameMilliseconds)
        var recent: [Float] = []
        var started: ContinuousClock.Instant?
        for await frame in frames {
            recent += frame.samples
            let change = tracker.add(try detector.probability(frame.samples))
            if change == .started, started == nil { started = frame.heard }
            if let at = started, !tracker.isSpeaking, tracker.silence >= 300 {
                let text = try await transcriber.text(recent)
                await ears.add(Ears.Trigger(at: at, text: text, isEcho: EchoCheck.isEcho(heard: text, of: await speech.recent)))
                started = nil
            }
            // Keep half a second from before the speech began.
            if started == nil, recent.count > 8_000 { recent.removeFirst(recent.count - 8_000) }
        }
    }
}

/// Everything taken for speech since it was last asked.
actor Ears {
    struct Trigger: Sendable {
        let at: ContinuousClock.Instant
        let text: String
        let isEcho: Bool
    }
    private var triggers: [Trigger] = []
    func add(_ trigger: Trigger) { triggers.append(trigger) }
    func take() -> [Trigger] {
        defer { triggers = [] }
        return triggers
    }
}

/// Her last few sentences.
actor SpeechLog {
    private var sentences: [String] = []
    func add(_ sentence: String) { sentences = (sentences + [sentence]).suffix(5) }
    var recent: String { sentences.joined(separator: " ") }
}

/// Simple made-up music, played by another process, as a music app would.
enum Music {
    static func start() throws -> Process {
        let url = URL.temporaryDirectory.appending(path: "samantha-bench-music.wav")
        try write(to: url)
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/afplay")
        process.arguments = ["-v", "0.5", url.path]
        try process.run()
        return process
    }

    /// Chords, a bass line and a soft beat, long enough for the whole test.
    private static func write(to url: URL) throws {
        let rate = 44_100.0, beat = 0.5
        let chords: [[Double]] = [[220, 261.6, 329.6], [174.6, 220, 261.6], [130.8, 164.8, 196], [196, 246.9, 293.7]]
        let seconds = 16.0
        var loop = [Float](repeating: 0, count: Int(seconds * rate))
        for i in loop.indices {
            let time = Double(i) / rate
            let chord = chords[Int(time / 4) % chords.count]
            let inBeat = time.truncatingRemainder(dividingBy: beat)
            let pluck = exp(-inBeat * 3)
            var value = chord.reduce(0) { $0 + sin(2 * .pi * $1 * time) + 0.4 * sin(4 * .pi * $1 * time) } * 0.08 * pluck
            value += sin(2 * .pi * chord[0] / 2 * time) * 0.15
            value += Double.random(in: -1...1) * 0.12 * exp(-inBeat * 40)
            loop[i] = Float(value)
        }
        let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(loop.count))!
        buffer.frameLength = AVAudioFrameCount(loop.count)
        for (i, sample) in loop.enumerated() { buffer.floatChannelData![0][i] = sample }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings)
        for _ in 0..<Int(20 * 60 / seconds) { try file.write(from: buffer) }
    }
}
