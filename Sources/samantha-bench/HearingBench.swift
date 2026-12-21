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

    private static let invented = [
        (id: "penelope", name: "Penelope", phrase: "Hey Penelope"), (id: "leo", name: "Leo", phrase: "Hey Leo"),
        (id: "andre", name: "André", phrase: "Hey André"), (id: "juniper", name: "Juniper", phrase: "Juniper"),
        (id: "olga", name: "Ольга", phrase: "Hey Ольга"),
    ]

    private static func said(_ text: String) -> String { text.replacing("Ольга", with: "Olga") }

    private static func profiles(_ options: Options) throws -> ([Profile], String) {
        let own = try Stage.store().profiles
        guard options.string("names", "usual") == "invented" else { return (own, "") }
        return (try invented.map { new in
            var profile = own[0]
            (profile.id, profile.name, profile.wakePhrase, profile.wakeVariants) = (new.id, new.name, new.phrase, [])
            try profile.validate()
            return profile
        }, "-invented")
    }

    private static func voices(_ options: Options) -> ([String], String) {
        switch options.string("voices", "usual") {
        case "fresh": (Recordings.freshVoices, "-fresh")
        case "mac": (Recordings.macVoices, "-mac")
        case "accents": (Recordings.accentVoices, "-accents")
        case "more-accents": (Recordings.moreAccentVoices, "-more-accents")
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

    private struct Heard: Codable {
        var utterances = 0
        var partials: [String] = []
        var finished: [String] = []

        init(_ events: [HearingEvent]) {
            for event in events {
                switch event {
                case .started: utterances += 1
                case .partial(let live): partials.append(live.text)
                case .finished(let text, _): finished.append(text)
                case .paused, .nothing: break
                }
            }
        }

        func keepsAwake(_ phrase: WakePhrase) -> Bool { finished.contains { phrase.request(in: $0) != nil } }
        func wakes(_ phrase: WakePhrase) -> String? {
            partials.first { phrase.request(in: $0, isUnfinished: true) != nil } ?? finished.first { phrase.request(in: $0) != nil }
        }
    }

    private static func heard(_ options: Options, _ listen: () async throws -> [[Heard]]) async throws -> [[Heard]] {
        let saved = options.string("texts", "")
        if !saved.isEmpty { return try JSONDecoder().decode([[Heard]].self, from: Data(contentsOf: URL(filePath: saved))) }
        let heard = try await listen()
        let file = options.string("save", "")
        if !file.isEmpty { try JSONEncoder().encode(heard).write(to: URL(filePath: file)) }
        return heard
    }

    private static func wakeItems(_ profile: Profile, _ voices: [String]) -> [Recordings.Item] {
        voices.enumerated().flatMap { v, voice in
            endings.enumerated().map { e, ending in
                let text = ending.isEmpty ? "\(profile.wakePhrase)." : "\(profile.wakePhrase), \(ending.prefix(1).lowercased() + ending.dropFirst())"
                return Recordings.Item(text: said(text), voice: voice, speed: [1, 1.15, 0.9][(v + e) % 3], noise: e % 2 == 0 ? nil : 20)
            }
        }
    }

    private static func spread(_ audio: [[Float]], over calls: Int) -> [[Float]] {
        stride(from: 0, to: audio.count, by: max(audio.count / max(calls, 1), 1)).map { audio[$0] }
    }

    static func wake(_ options: Options) async throws {
        let (profiles, _) = try profiles(options), (voices, suffix) = voices(options), calls = options.int("calls", 100)
        if options.string("room", "near") == "talk" { return try await wakeOverTalk(options) }
        let isFar = options.string("room", "near") == "far"
        let heard = try await heard(options) {
            let listener = try await Listener.load()
            let collector = collect(listener)
            var all: [[Heard]] = []
            for profile in profiles {
                var each: [Heard] = []
                for samples in try await spread(Recordings.load("wake-\(profile.id)" + suffix, wakeItems(profile, voices)), over: calls) {
                    try await events(listener, isFar ? Recordings.acrossTheRoom(samples) : samples)
                    try await Task.sleep(for: .milliseconds(2))
                    each.append(Heard(await collector.take()))
                }
                all.append(each)
            }
            return all
        }
        for (profile, each) in zip(profiles, heard) {
            let phrase = WakePhrase(profile)
            let missed = each.filter { !$0.keepsAwake(phrase) }
            for (text, count) in Dictionary(grouping: missed, by: { $0.finished.last ?? "nothing" }).mapValues(\.count).sorted(by: { $0.value > $1.value }) {
                print("  missed \(count)x, heard \"\(text)\"")
            }
            print("  \(missed.count { $0.wakes(phrase) != nil }) woke on a partial, then slept again because the whole sentence missed it")
            report("\(profile.name): at least 95% of wake phrases caught", (each.count - missed.count) * 100 >= each.count * 95, "\(each.count - missed.count) of \(each.count)")
        }
    }

    private static func wakeOverTalk(_ options: Options) async throws {
        let (profiles, _) = try profiles(options), (voices, suffix) = voices(options), calls = options.int("calls", 100)
        func loudness(_ samples: [Float]) -> Float { (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot() }
        let heard = try await heard(options) {
            var talk = try LibriSpeech.clips("test-clean").makeIterator(), background: [Float] = []
            let listener = try await Listener.load()
            let collector = collect(listener)
            var all: [[Heard]] = []
            for profile in profiles {
                var inTime: [Heard] = [], later: [Heard] = []
                for samples in try await spread(Recordings.load("wake-\(profile.id)" + suffix, wakeItems(profile, voices)), over: calls) {
                    let before = 4 * 16_000, length = before + samples.count + 10 * 16_000
                    while background.count < length, let clip = talk.next() { background += try Recordings.read(clip.url) }
                    let under = Array(background.prefix(length))
                    background.removeFirst(min(length, background.count))
                    let level = loudness(samples) / max(loudness(under), 1e-6) * pow(10, -0.5)
                    var mixed = under.map { $0 * level }
                    for (i, sample) in samples.enumerated() { mixed[before + i] += sample }
                    let limit = Double(before + samples.count) / 16_000 + 2
                    let events = try await timed(listener, collector, mixed)
                    inTime.append(Heard(events.filter { $0.seconds <= limit }.map(\.event)))
                    later.append(Heard(events.filter { $0.seconds > limit }.map(\.event)))
                }
                all += [inTime, later]
            }
            return all
        }
        for (i, profile) in profiles.enumerated() {
            let phrase = WakePhrase(profile), woke = zip(heard[2 * i], heard[2 * i + 1]).map { ($0.wakes(phrase) != nil, $1.wakes(phrase) != nil) }
            let inTime = woke.count { $0.0 }, late = woke.count { !$0.0 && $0.1 }
            report("\(profile.name): over talk 10 dB quieter, woken within 2 s of the call", inTime * 100 >= woke.count * 95, "\(inTime) of \(woke.count), \(late) later")
        }
    }

    private static func timed(_ listener: Listener, _ collector: Collector, _ samples: [Float]) async throws -> [(seconds: Double, event: HearingEvent)] {
        let audio = Recordings.inRoom(samples, then: 1.2)
        var heard: [(seconds: Double, event: HearingEvent)] = []
        for offset in stride(from: 0, through: audio.count - Stage.frame, by: Stage.frame) {
            try await listener.hear(.init(samples: Array(audio[offset..<offset + Stage.frame]), heard: .now))
            await listener.settle()
            await Task.yield()
            heard += await collector.take().map { (Double(offset + Stage.frame) / 16_000, $0) }
        }
        try await Task.sleep(for: .milliseconds(2))
        return heard + (await collector.take().map { (Double(audio.count) / 16_000, $0) })
    }

    private static var lookalikes: [String] {
        SpokenCommands.otherNames.flatMap { name in SpokenCommands.greetingsToOthers.map { $0.replacing("OTHER", with: name) } }
    }

    static func falseWakes(_ options: Options) async throws {
        let hours = Double(options.string("hours", "8"))!
        let (profiles, suffix) = try profiles(options)
        let mentions = profiles.flatMap { profile in SpokenCommands.mentions.map { said($0.replacing("NAME", with: profile.name)) } }
        let heard = try await heard(options) {
            let clips = try LibriSpeech.clips("test-clean") + LibriSpeech.clips("dev-clean")
            let listener = try await Listener.load()
            let collector = collect(listener)
            var books: [Heard] = [], seconds = 0.0
            let start = ContinuousClock.now, processor = clock()
            for clip in clips where seconds < hours * 3_600 {
                try await events(listener, Recordings.read(clip.url), silence: 0.6)
                seconds += clip.seconds + 0.6
                books.append(Heard(await collector.take()))
            }
            print(String(
                format: "%.1f hours of speech in %.0f s. Processor time %.1f%% of the audio's length",
                seconds / 3_600, start.millisecondsToNow / 1_000, Double(clock() - processor) / Double(CLOCKS_PER_SEC) / max(seconds, 1) * 100))
            guard seconds >= hours * 3_600 else { throw BenchError("There are only \(seconds / 3_600) hours of audio") }
            let items = (lookalikes + mentions).enumerated().map { n, text in
                Recordings.Item(text: text, voice: Recordings.voices[n % Recordings.voices.count], speed: [1, 1.15, 0.9][n % 3], noise: n % 2 == 0 ? nil : 20)
            }
            var others: [Heard] = []
            for samples in try await Recordings.load("lookalikes" + suffix, items) {
                try await events(listener, samples)
                try await Task.sleep(for: .milliseconds(2))
                others.append(Heard(await collector.take()))
            }
            return [books, others]
        }
        let phrases = profiles.map(WakePhrase.init)
        var counts = [Int](repeating: 0, count: profiles.count), alike = counts
        let checking = ContinuousClock().measure {
            for (i, phrase) in phrases.enumerated() {
                for text in heard[0].compactMap({ $0.wakes(phrase) }) {
                    counts[i] += 1
                    print("  \(profiles[i].name) woke on \"\(text)\"")
                }
                for text in heard[1].compactMap({ $0.wakes(phrase) }) {
                    alike[i] += 1
                    print("  \(profiles[i].name) woke on a look-alike, \"\(text)\"")
                }
            }
        }
        let texts = heard.joined().reduce(0) { $0 + $1.partials.count + $1.finished.count } * phrases.count
        print(String(format: "%d utterances of books. Checking took %.1f µs a sentence", heard[0].reduce(0) { $0 + $1.utterances }, checking / .microseconds(1) / Double(max(texts, 1))))
        for (profile, count) in zip(profiles, counts) { report("\(profile.name): at most 1 false wake in \(Int(hours)) h", count <= 1, "\(count)") }
        report("All on: at most 3 false wakes", counts.reduce(0, +) <= 3, "\(counts.reduce(0, +))")
        for (profile, count) in zip(profiles, alike) {
            report("\(profile.name): no wake on \(heard[1].count) greetings to other names and mentions", count == 0, "\(count)")
        }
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
