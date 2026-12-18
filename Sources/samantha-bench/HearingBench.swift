import Foundation
import SamanthaCore
import SamanthaSession
import SamanthaSpeech

enum HearingBench {
    private static func events(_ listener: Listener, _ samples: [Float], silence seconds: Double = 1.2) async throws {
        let audio = Recordings.inRoom(samples, before: 0.4, then: seconds)
        for offset in stride(from: 0, through: audio.count - Stage.frame, by: Stage.frame) {
            try await listener.hear(.init(samples: Array(audio[offset..<offset + Stage.frame]), heard: .now))
            await listener.settle()
        }
    }

    actor Collector {
        private var events: [HearingEvent] = []
        func add(_ event: HearingEvent) { events.append(event) }
        func take() -> [HearingEvent] { defer { events = [] }; return events }
    }

    private static func collect(_ listener: Listener) -> Collector {
        let collector = Collector()
        Task { for await event in listener.events { await collector.add(event) } }
        return collector
    }

    private static func voices(_ options: Options) -> ([String], String) {
        switch options.string("voices", "usual") {
        case "fresh": (Recordings.freshVoices, "-fresh")
        case "mac": (Recordings.macVoices, "-mac")
        default: (Recordings.voices, "")
        }
    }

    static func commands(_ options: Options) async throws {
        let profiles = try Stage.store().profiles
        let (voices, suffix) = voices(options)
        let items = SpokenCommands.all.enumerated().map { Recordings.Item(text: $1.say, voice: voices[$0 % voices.count]) }
        let audio = try await Recordings.load("commands" + suffix, items)
        let listener = try await Listener.load { Session.isComplete($0, profiles: profiles) }
        let collector = collect(listener)
        await listener.attend(.awake)
        var right = 0
        for (command, samples) in zip(SpokenCommands.all, audio) {
            try await events(listener, samples)
            try await Task.sleep(for: .milliseconds(2))
            let texts = await collector.take().compactMap { if case .finished(let text, _) = $0 { text } else { nil } }
            let understood = texts.map { SpokenCommands.meaning($0, profiles) }
            if understood == [command.means] { right += 1 } else { print("  said \"\(command.say)\", heard \(texts), understood \(understood.map { $0 ?? "nothing" })") }
        }
        report("At least 95 of 100 commands understood exactly", right * 100 >= audio.count * 95, "\(right) of \(audio.count)")
    }

    static func goodbyes() async throws {
        let profiles = try Stage.store().profiles
        let voices = Recordings.voices + Recordings.macVoices
        var items: [Recordings.Item] = [], expected: [(profile: Profile, text: String, isGoodbye: Bool)] = []
        for profile in profiles where ["samantha", "jarvis"].contains(profile.id) {
            for (index, text) in (SpokenCommands.goodbyes.map { ($0, true) } + SpokenCommands.notGoodbyes.map { ($0, false) }).enumerated() {
                let said = text.0.replacing("NAME", with: profile.name)
                for take in 0..<(text.1 ? 4 : 2) {
                    let n = index * 4 + take + (profile.id == "jarvis" ? 1 : 0)
                    items.append(.init(text: said, voice: voices[n % voices.count], speed: [1, 1.15, 0.9][n % 3], noise: take % 2 == 0 ? nil : 20))
                    expected.append((profile, said, text.1))
                }
            }
        }
        let audio = try await Recordings.load("goodbyes", items)
        let listener = try await Listener.load { Session.isComplete($0, profiles: profiles) }
        let collector = collect(listener)
        await listener.attend(.awake)
        var caught = 0, slept = 0
        for (wanted, samples) in zip(expected, audio) {
            try await events(listener, samples)
            try await Task.sleep(for: .milliseconds(2))
            let texts = await collector.take().compactMap { if case .finished(let text, _) = $0 { text } else { nil } }
            let sleeps = texts.contains { SpokenControl.parse($0, active: wanted.profile, all: profiles) == .sleep }
            if sleeps, wanted.isGoodbye { caught += 1 }
            if sleeps, !wanted.isGoodbye { slept += 1 }
            if sleeps != wanted.isGoodbye { print("  said \"\(wanted.text)\" to \(wanted.profile.name), heard \(texts), \(sleeps ? "went to sleep" : "stayed awake")") }
        }
        let goodbyes = expected.count { $0.isGoodbye }
        report("At least 95% of spoken goodbyes end the conversation", caught * 100 >= goodbyes * 95, "\(caught) of \(goodbyes)")
        report("No other request ends it", slept == 0, "\(slept) of \(expected.count - goodbyes)")
    }

    static func shortcut() async throws {
        let items = ["I left the keys on the kitchen table and then I went to the garden", "Scroll down.", "What's the capital", "of Australia?"]
            .map { Recordings.Item(text: $0, voice: Recordings.voices[0]) }
        let audio = try await Recordings.load("shortcut", items)
        let listener = try await Listener.load()
        let collector = collect(listener)
        func texts() async throws -> [String] {
            try await Task.sleep(for: .milliseconds(5))
            return await collector.take().compactMap { if case .finished(let text, _) = $0 { text } else { nil } }
        }
        await listener.attend(.asleep)
        try await events(listener, audio[0], silence: 0.1)
        await listener.startOver()
        await listener.attend(.awake)
        try await events(listener, audio[1])
        let fresh = try await texts()
        report("Only what follows the shortcut is heard", fresh.map(Words.normalized) == [["scroll", "down"]], "\(fresh)")

        await listener.keepOpen(true)
        try await events(listener, audio[2], silence: 1.5)
        try await events(listener, audio[3], silence: 1.5)
        let early = try await texts()
        await listener.keepOpen(false)
        await listener.finishNow()
        try await events(listener, [], silence: 0.5)
        let held = try await texts()
        report("A held shortcut waits through pauses", early.isEmpty && held.count == 1 && Words.normalized(held[0]).suffix(2) == ["of", "australia"], "\(early) \(held)")
    }

    private static let endings = ["", "", "", "", "Scroll down.", "Open Safari.", "What's the time?", "Show numbers.", "How are you today?", "Stop."]

    static func wake(_ options: Options) async throws {
        let profiles = try Stage.store().profiles
        let (voices, suffix) = voices(options)
        let listener = try await Listener.load()
        let collector = collect(listener)
        for profile in profiles {
            var items: [Recordings.Item] = []
            for (v, voice) in voices.enumerated() {
                for (e, ending) in endings.enumerated() {
                    let text = ending.isEmpty ? "\(profile.wakePhrase)." : "\(profile.wakePhrase), \(ending.prefix(1).lowercased() + ending.dropFirst())"
                    items.append(.init(text: text, voice: voice, speed: [1, 1.15, 0.9][(v + e) % 3], noise: e % 2 == 0 ? nil : 20))
                }
            }
            let audio = try await Recordings.load("wake-\(profile.id)" + suffix, items)
            let phrase = WakePhrase(profile)
            var caught = 0, missed: [String: Int] = [:]
            for samples in audio {
                try await events(listener, samples)
                try await Task.sleep(for: .milliseconds(2))
                let texts = await collector.take().compactMap(text)
                if texts.contains(where: { phrase.request(in: $0) != nil }) { caught += 1 } else { missed[texts.last ?? "nothing", default: 0] += 1 }
            }
            for (text, count) in missed.sorted(by: { $0.value > $1.value }) { print("  missed \(count)x, heard \"\(text)\"") }
            report("\(profile.name): at least 95% of wake phrases caught", caught * 100 >= audio.count * 95, "\(caught) of \(audio.count)")
        }
    }

    private static func text(_ event: HearingEvent) -> String? {
        switch event {
        case .partial(let live): live.text
        case .finished(let text, _): text
        case .started, .paused, .nothing: nil
        }
    }

    static func falseWakes(_ options: Options) async throws {
        let hours = Double(options.string("hours", "8"))!
        let profiles = try Stage.store().profiles
        let phrases = profiles.map(WakePhrase.init)
        let clips = try LibriSpeech.clips("test-clean") + LibriSpeech.clips("dev-clean")
        let listener = try await Listener.load()
        let collector = collect(listener)
        var counts = [Int](repeating: 0, count: profiles.count), seconds = 0.0, utterances = 0
        let start = ContinuousClock.now, processor = clock()
        for clip in clips where seconds < hours * 3_600 {
            try await events(listener, Recordings.read(clip.url), silence: 0.6)
            seconds += clip.seconds + 0.6
            let heard = await collector.take()
            utterances += heard.count { $0 == .started }
            for (i, phrase) in phrases.enumerated() {
                if let text = heard.compactMap(text).first(where: { phrase.request(in: $0) != nil }) {
                    counts[i] += 1
                    print("  \(profiles[i].name) woke on \"\(text)\" in \(clip.url.lastPathComponent)")
                }
            }
        }
        print(String(
            format: "%.1f hours of speech, %d utterances, in %.0f s. Processor time %.1f%% of the audio's length",
            seconds / 3_600, utterances, start.millisecondsToNow / 1_000, Double(clock() - processor) / Double(CLOCKS_PER_SEC) / seconds * 100))
        guard seconds >= hours * 3_600 else { throw BenchError("There are only \(seconds / 3_600) hours of audio") }
        for (profile, count) in zip(profiles, counts) { report("\(profile.name): at most 1 false wake in \(Int(hours)) h", count <= 1, "\(count)") }
        report("All three on: at most 3 false wakes", counts.reduce(0, +) <= 3, "\(counts.reduce(0, +))")
    }

    static func idle() async throws {
        let listener = try await Listener.load()
        let silence = (0..<(16_000 * 300)).map { _ in Float.random(in: -0.001...0.001) }
        let before = clock()
        try await events(listener, silence)
        let percent = Double(clock() - before) / Double(CLOCKS_PER_SEC) / 300 * 100
        report("Listening to a quiet room, without the microphone itself, under 3% of a core", percent < 3, String(format: "%.2f%%", percent))
    }
}
