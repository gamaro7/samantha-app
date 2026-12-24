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

    static func texts(of audio: [[Float]]) async throws -> [String] {
        let listener = try await Stage.listener(for: Stage.store().profiles), collector = collect(listener)
        await listener.attend(.awake)
        var texts: [String] = []
        for samples in audio {
            try await events(listener, samples)
            try await Task.sleep(for: .milliseconds(2))
            texts.append(await collector.take().compactMap { if case .finished(let text, _) = $0 { text } else { nil } }.joined(separator: " "))
        }
        return texts
    }

    static func voices(_ options: Options) -> ([String], String) {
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
        let listener = try await Stage.listener(for: profiles)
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
        let listener = try await Stage.listener(for: profiles)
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

        let ears = PhoneEars(), browser = 48_000, piece = browser / 10
        Task { for await frame in ears.frames { try? await listener.hear(frame) } }
        let sent = try Resampler(from: 16_000, to: Double(browser)).convert(Recordings.inRoom(audio[2], before: 0.4, then: 1.5) + Recordings.inRoom(audio[3], then: 0.3), isLast: true)
        await listener.startOver()
        await listener.keepOpen(true)
        _ = ears.talk(true)
        for start in stride(from: 0, to: sent.count, by: piece) {
            ears.hear(Array(sent[start..<min(start + piece, sent.count)]), rate: browser)
            try await Task.sleep(for: .milliseconds(100))
        }
        let during = try await texts()
        await listener.keepOpen(false)
        _ = ears.talk(false)
        await listener.finishNow()
        let stopped = ContinuousClock.now
        var line: [String] = []
        for _ in 0..<600 where line.isEmpty { line = try await texts() }
        let waited = stopped.duration(to: .now), waitsForTheLine = ears.place == .phone
        ears.ended()
        report(
            "A line from the phone is heard whole after the tap that ends it",
            during.isEmpty && line.count == 1 && Words.normalized(line[0]).suffix(2) == ["of", "australia"] && waitsForTheLine && ears.place == .mac,
            "\(during) \(line) \(ms(waited)) after the tap")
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
                case .failed(let problem): print("Hearing failed: \(problem)")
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
        if ["talk", "chat"].contains(options.string("room", "near")) { return try await wakeOverTalk(options) }
        let isFar = options.string("room", "near") == "far"
        let heard = try await heard(options) {
            let listener = try await Stage.listener(for: profiles)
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

    private struct Talk {
        private var clips: IndexingIterator<[LibriSpeech.Clip]>
        private var samples: [Float] = []

        init() throws { clips = try LibriSpeech.clips("test-clean").makeIterator() }

        mutating func next(_ count: Int) throws -> [Float] {
            while samples.count < count, let clip = clips.next() { samples += try Recordings.read(clip.url) }
            defer { samples.removeFirst(min(count, samples.count)) }
            return Array(samples.prefix(count))
        }
    }

    private struct Call {
        let audio: [Float]
        let start: Int
        let end: Int
    }

    private static func loudness(_ samples: some Collection<Float>) -> Float {
        (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot()
    }

    private static func overTalk(_ samples: [Float], _ talk: inout Talk, decibels: Int) throws -> Call {
        let before = 4 * 16_000, under = try talk.next(before + samples.count + 4 * 16_000)
        let level = loudness(samples) / max(loudness(under), 1e-6) * pow(10, -Float(decibels) / 20)
        var mixed = under.map { $0 * level }
        for (i, sample) in samples.enumerated() { mixed[before + i] += sample }
        return Call(audio: mixed, start: before, end: before + samples.count)
    }

    private static func afterChat(_ samples: [Float], _ chat: [Float], pause seconds: Double) -> Call {
        let call = samples.dropFirst(Int(Recordings.firstSound(samples, above: 0.1) * 16_000))
        let before = chat + [Float](repeating: 0, count: Int(seconds * 16_000))
        return Call(audio: before + call + [Float](repeating: 0, count: 5 * 16_000), start: before.count, end: before.count + call.count)
    }

    private static func calls(_ options: Options, _ profile: Profile) async throws -> [Call] {
        let (voices, suffix) = voices(options), count = options.int("calls", 100)
        let said = try await spread(Recordings.load("wake-\(profile.id)" + suffix, wakeItems(profile, voices)), over: count)
        if options.string("room", "near") == "chat" {
            let items = voices.enumerated().flatMap { v, voice in
                SpokenCommands.chats.enumerated().map { Recordings.Item(text: $1, voice: voice, speed: [1, 1.15, 0.9][(v + $0) % 3], noise: $0 % 2 == 0 ? nil : 20) }
            }
            let chats = try await spread(Recordings.load("chats" + suffix, items), over: count)
            return zip(said, chats).enumerated().map { afterChat($1.0, $1.1, pause: [0.15, 0.3, 0.5][$0 % 3]) }
        }
        var talk = try Talk()
        return try said.map { try overTalk($0, &talk, decibels: options.int("below", 10)) }
    }

    private struct Outcome {
        var woke: Double?
        var sleptAgain = 0
    }

    private static func outcome(_ call: Call, _ phrase: WakePhrase, _ listener: Listener, _ collector: Collector) async throws -> Outcome {
        let audio = Recordings.inRoom(call.audio, then: 1.2)
        var outcome = Outcome(), isAwake = false
        for offset in stride(from: 0, through: audio.count - Stage.frame, by: Stage.frame) {
            try await listener.hear(.init(samples: Array(audio[offset..<offset + Stage.frame]), heard: .now))
            await listener.settle()
            await Task.yield()
            for event in await collector.take() {
                let heard = Heard([event])
                if !isAwake, heard.wakes(phrase) != nil {
                    outcome.woke = Double(offset + Stage.frame) / 16_000
                    guard heard.finished.isEmpty else { return try await rest(listener, collector, outcome) }
                    isAwake = true
                    await listener.attend(.awake)
                } else if isAwake, !heard.finished.isEmpty {
                    if heard.keepsAwake(phrase) { return try await rest(listener, collector, outcome) }
                    print("  slept again on \"\(heard.finished.joined(separator: " "))\"")
                    (isAwake, outcome) = (false, Outcome(sleptAgain: outcome.sleptAgain + 1))
                    await listener.attend(.asleep)
                }
            }
        }
        return try await rest(listener, collector, outcome)
    }

    private static func rest(_ listener: Listener, _ collector: Collector, _ outcome: Outcome) async throws -> Outcome {
        await listener.attend(.asleep)
        try await listener.reset()
        try await Task.sleep(for: .milliseconds(5))
        _ = await collector.take()
        return outcome
    }

    private static func wakeOverTalk(_ options: Options) async throws {
        let (profiles, _) = try profiles(options)
        let listener = try await Stage.listener(for: profiles)
        let collector = collect(listener)
        let place = options.string("room", "near") == "chat" ? "after talking to someone" : "over talk \(options.int("below", 10)) dB quieter"
        for profile in profiles {
            let phrase = WakePhrase(profile)
            var inTime = 0, late = 0, early = 0, sleptAgain = 0, total = 0
            for call in try await calls(options, profile) {
                let outcome = try await outcome(call, phrase, listener, collector)
                total += 1
                sleptAgain += outcome.sleptAgain
                guard let woke = outcome.woke else { continue }
                if woke < Double(call.start) / 16_000 { early += 1 } else if woke <= Double(call.end) / 16_000 + 2 { inTime += 1 } else { late += 1 }
            }
            report("\(profile.name): \(place), woken within 2 s of the call", inTime * 100 >= total * 95, "\(inTime) of \(total), \(late) later, \(early) before the call, slept again \(sleptAgain) times")
        }
    }

    private static var lookalikes: [String] {
        SpokenCommands.otherNames.flatMap { name in SpokenCommands.greetingsToOthers.map { $0.replacing("OTHER", with: name) } }
    }

    private static func raisedQuotes(_ profile: Profile) async throws -> [[Float]] {
        let items = Recordings.voices.flatMap { voice in SpokenCommands.quoting.map { Recordings.Item(text: $0, voice: voice) } }
        let calls = try await Recordings.load("wake-\(profile.id)", wakeItems(profile, Recordings.voices))
        return try await Recordings.load("quoting", items).enumerated().map { i, before in
            let call = calls[i / SpokenCommands.quoting.count * endings.count + i % 4], from = Int(Recordings.firstSound(call, above: 0.1) * 16_000)
            let level = loudness(before) / loudness(call) * pow(10, 0.2)
            return before + [Float](repeating: 0, count: 1_600) + call[from...].map { $0 * level }
        }
    }

    static func falseWakes(_ options: Options) async throws {
        let hours = Double(options.string("hours", "8"))!
        let (profiles, suffix) = try profiles(options)
        let isOverTalk = options.string("room", "near") == "talk"
        let mentions = profiles.flatMap { profile in SpokenCommands.mentions.map { said($0.replacing("NAME", with: profile.name)) } }
        let quotes = profiles.flatMap { profile in
            Recordings.voices.enumerated().flatMap { v, voice in
                SpokenCommands.quotes.enumerated().map { q, text in
                    let phrase = said(profile.wakePhrase)
                    return Recordings.Item(text: text.replacing("PHRASE", with: phrase.prefix(1).lowercased() + phrase.dropFirst()), voice: voice, speed: [1, 1.15, 0.9][(v + q) % 3], noise: q % 2 == 0 ? nil : 20)
                }
            }
        }
        let heard = try await heard(options) {
            let clips = try LibriSpeech.clips("test-clean") + LibriSpeech.clips("dev-clean")
            let listener = try await Stage.listener(for: profiles)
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
            func listen(_ samples: [[Float]]) async throws -> [Heard] {
                var talk = try Talk(), heard: [Heard] = []
                for samples in samples {
                    try await events(listener, isOverTalk ? overTalk(samples, &talk, decibels: 10).audio : samples)
                    try await Task.sleep(for: .milliseconds(2))
                    heard.append(Heard(await collector.take()))
                }
                return heard
            }
            let others = try await listen(Recordings.load("lookalikes" + suffix, items))
            var raised: [[Float]] = []
            for profile in profiles { raised += try await raisedQuotes(profile) }
            let quoted = try await listen(Recordings.load("quotes" + suffix, quotes) + raised)
            return [books, others, quoted]
        }
        let phrases = profiles.map(WakePhrase.init)
        var counts = [Int](repeating: 0, count: profiles.count), alike = counts, quoted = counts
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
                for text in heard[2].compactMap({ $0.wakes(phrase) }) {
                    quoted[i] += 1
                    print("  \(profiles[i].name) woke on a quoted call, \"\(text)\"")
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
        for (profile, count) in zip(profiles, quoted) { report("\(profile.name): no wake on \(heard[2].count) sentences that quote a call", count == 0, "\(count)") }
    }

    static func idle(_ options: Options) async throws {
        let listener = try await Stage.listener(for: Stage.store().profiles)
        let seconds = 300, isOverTalk = options.string("room", "near") == "talk"
        var talk = try Talk()
        let audio = isOverTalk ? try talk.next(16_000 * seconds) : (0..<(16_000 * seconds)).map { _ in Float.random(in: -0.001...0.001) }
        var passes = 0, transcribing = Duration.zero
        let before = clock()
        for offset in stride(from: 0, through: audio.count - Stage.frame, by: Stage.frame) {
            try await listener.hear(.init(samples: Array(audio[offset..<offset + Stage.frame]), heard: .now))
            let spent = await ContinuousClock().measure { await listener.settle() }
            if spent > .milliseconds(5) { (passes, transcribing) = (passes + 1, transcribing + spent) }
        }
        let percent = Double(clock() - before) / Double(CLOCKS_PER_SEC) / Double(seconds) * 100
        if isOverTalk {
            return print(String(
                format: "Asleep through constant talk: %.1f transcriptions a minute, transcribing %.1f%% of the time, %.2f%% of a core",
                Double(passes) * 60 / Double(seconds), transcribing / .seconds(seconds) * 100, percent))
        }
        report("Listening to a quiet room, without the microphone itself, under 3% of a core", percent < 3, String(format: "%.2f%%", percent))
    }
}
