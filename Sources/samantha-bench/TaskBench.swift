import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaTesting

enum TaskBench {
    static func isWarm(_ input: TurnInput) -> Bool {
        input.history.count == 2 * SimulatedTasks.earlier.count && input.instructions.contains(SimulatedTasks.notes[0])
            && SimulatedTasks.earlier.enumerated().allSatisfy { index, exchange in
                input.history[2 * index].text.contains(exchange.said) && input.history[2 * index + 1].text.contains(exchange.reply)
            }
    }

    static func remembered() async throws -> String {
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha notes \(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let recall = Recall(file: folder.appending(path: "Memories.json"))
        let notes = SimulatedTasks.notes
        for (index, note) in notes.enumerated() {
            await recall.add(Moment(.you, "Hello", at: .now.addingTimeInterval(Double(index - notes.count) * 2 * 86_400)))
            _ = try await recall.settle(with: FakeBrain(replies: [note]), as: "Samantha")
        }
        guard await recall.notes.count == notes.count else { throw BenchError("The notes were merged, so they are over the budget") }
        return await recall.remembered
    }

    struct Talked: Sendable, Troubled {
        func show(_ details: [String]) {
            print("         said: \(said.joined(separator: " "))")
            for detail in details { print("         \(detail)") }
            Judging.show(replies)
        }

        let said: [String]
        let replies: [String]
        let notices: [String]
        let seconds: Double
        let usage: Usage
        let taught: [Lesson]
        let waits: [Double]
        let errors: [BrainError]
        let timedOut: Bool
        let patience: Duration
        let answering: Double
        let stopped: Int
        let sentBack: [String]

        var trouble: String? {
            if timedOut { return "It didn't finish within \(Int(patience.components.seconds / 60)) minutes." }
            if let notice = notices.last { return notice }
            let spoken = said.joined(separator: " ")
            if spoken.contains(Session.tooLong) { return Session.tooLong }
            return spoken.firstMatch(of: /That keeps failing\..*?Shall I go on\?/).map { String($0.output) }
        }
    }

    @dynamicMemberLookup
    struct Played: Sendable {
        let world: SimulatedMac.World
        let talked: Talked
        subscript<Value>(dynamicMember part: KeyPath<Talked, Value>) -> Value { talked[keyPath: part] }

        func show() {
            var details = ["did: \(world.done)\(world.asked.isEmpty ? "" : ", asked about \(world.asked.map(\.action))")"]
            if !talked.taught.isEmpty { details.append("taught: \(talked.taught.map { "\($0.when) → \($0.how)" })") }
            if !world.sent.isEmpty { details.append("sent: \(world.sent.map { "\($0.app) to \($0.to): \($0.text)" })") }
            if !talked.notices.isEmpty { details.append("notices: \(talked.notices)") }
            if !talked.errors.isEmpty { details.append("AI errors: \(talked.errors)") }
            if talked.timedOut { details.append("didn't finish in time") }
            if !talked.sentBack.isEmpty { details.append("sent back as not English: \(talked.sentBack)") }
            talked.show(details)
        }
    }

    static func learned(_ lessons: Lessons) async {
        let messaging = ["Opened WhatsApp", "Pressed Amy in WhatsApp", "Typed in Type a message in WhatsApp", "Pressed Send in WhatsApp"]
        await lessons.learn(from: "Tell Amy on WhatsApp I'll be at the station at six", steps: messaging)
        await lessons.learn(from: "Put oat milk and coffee on my shopping list", steps: ["Opened Notes", "Typed in Note in Notes"])
        await lessons.learn(from: "Switch to dark mode", steps: ["Opened System Settings", "Pressed Appearance in System Settings", "Pressed Dark in System Settings"])
    }

    static func week(before now: Date) -> [Moment] {
        let calendar = Calendar.current
        func at(_ days: Int, _ hour: Int, _ minute: Int) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: calendar.date(byAdding: .day, value: -days, to: now) ?? now) ?? now
        }
        let earlier = max(calendar.startOfDay(for: now), now.addingTimeInterval(-7_200))
        let talk: [(Date, Moment.Kind, String, String?)] = [
            (at(6, 9, 10), .you, "Good morning, what's the weather like?", nil),
            (at(6, 9, 10), .reply, "Sunny and nineteen degrees.", nil),
            (at(5, 12, 30), .you, "Send Pedro a WhatsApp saying see you at eight", nil),
            (at(5, 12, 31), .did, "Sent a message in WhatsApp", "To Pedro"),
            (at(4, 18, 20), .you, "Put oat milk and coffee on my shopping list", nil),
            (at(4, 18, 20), .did, "Opened Notes", nil),
            (at(4, 18, 21), .did, "Typed in Note in Notes", nil),
            (at(3, 10, 5), .you, "Email Dana the slides for the Porto trip", nil),
            (at(3, 10, 6), .failed, "Opened Mail", "Mail has no account set up."),
            (at(3, 10, 6), .reply, "Mail isn't set up yet, so the slides weren't sent.", nil),
            (at(2, 21, 40), .you, "We're going to Vienna in June, I can't wait", nil),
            (at(2, 21, 40), .reply, "Vienna in June sounds lovely. The concerts in the park start then.", nil),
            (at(2, 21, 42), .you, "Any tips for the opera?", nil),
            (at(2, 21, 42), .reply, "Standing tickets go on sale ninety minutes before, and they're cheap.", nil),
            (at(1, 8, 15), .you, "Tell Amy on WhatsApp I'll be at the station at six", nil),
            (at(1, 8, 16), .did, "Opened WhatsApp", nil),
            (at(1, 8, 16), .did, "Pressed Amy in WhatsApp", nil),
            (at(1, 8, 16), .did, "Pressed Send in WhatsApp", nil),
            (at(1, 13, 0), .you, "Play some music", nil),
            (at(1, 13, 0), .did, "Opened Music", nil),
            (at(1, 19, 45), .you, "Switch to dark mode", nil),
            (at(1, 19, 45), .did, "Chose Dark", nil),
            (earlier, .you, "Search for trains to Porto on Saturday", nil),
            (earlier.addingTimeInterval(20), .did, "Typed in Safari", nil),
            (earlier.addingTimeInterval(40), .reply, "The first train leaves at 7:05 and takes three hours.", nil),
        ]
        return talk.map { Moment($0.1, $0.2, detail: $0.3, by: $0.1 == .you ? nil : "Samantha", at: $0.0) }
    }

    private actor Watch {
        private(set) var notices: [String] = []
        private(set) var answering = Duration.zero
        private(set) var turn = 0
        private var state = Session.State.asleep, isWorking = false, hasBegun = false, asked: ContinuousClock.Instant?

        func begin(_ turn: Int) { (hasBegun, self.turn) = (false, turn) }
        func add(_ update: Session.Update) {
            if case .happened(let moment) = update, moment.kind != .you { hasBegun = true }
            guard case .status(let status) = update else { return }
            (state, isWorking) = (status.state, status.isWorking)
            if status.state == .needsYou, asked == nil { asked = .now }
            if status.state != .needsYou, let since = asked { (answering, asked) = (answering + (.now - since), nil) }
            if [.thinking, .acting, .speaking].contains(status.state) { hasBegun = true }
            if let notice = status.notice?.text, notices.last != notice { notices.append(notice) }
        }
        var isFinished: Bool { hasBegun && !isWorking && [.listening, .asleep, .paused].contains(state) }
        var isListening: Bool { state == .listening }
        var isPaused: Bool { state == .paused }
    }

    struct Stops: Sendable {
        let after: [Int], steps: @Sendable () async -> Int
        static let goingOn = ["Okay, pick up where you left off.", "I'm done, go on with the rest."]
    }

    static func run(_ options: Options) async throws {
        let (brain, name) = try await Connections.brain(options)
        let speaking = options.string("speaking", "")
        let profiles = try Stage.store().profiles.map { profile in
            var profile = profile
            if !speaking.isEmpty { profile.speakingRules += "\n- " + speaking }
            return profile
        }
        let chosen = options.string("as", "both")
        let names = ["both": ["samantha", "jarvis"], "all": ["samantha", "jarvis", "alfred"]][chosen] ?? [chosen]
        let cast = profiles.filter { names.contains($0.id) }
        let only = options.string("case", "")
        let isLearning = options.string("learning", "on") == "on"
        let isLong = options.string("context", "short") == "long", isSpoken = options.string("spoken", "off") == "on", hasPictures = options.string("pictures", "off") == "on"
        let times = options.int("times", 1), steps = options.string("after", "").components(separatedBy: " / ").filter { !$0.isEmpty }
        guard !cast.isEmpty else { throw BenchError("Use --as samantha, jarvis, alfred, both or all") }
        let remembered = isLong ? try await remembered() : ""
        print("\n\(name), learning \(isLearning ? "on" : "off"), \(isLong ? "long" : "short") context, \(isSpoken ? "spoken" : "typed"), \(hasPictures ? "with" : "without") pictures\(speaking.isEmpty ? "" : ", speaking rule: \(speaking)")")
        var passed = 0, total = 0, rounds = 0, claimed = 0, lookedBack = 0, needingEarlier = 0, usedEarlier = 0, unjudged = 0, retried = 0, sentBack = 0
        var timings = Timings(), waits = Timings(), usage = Usage(), longestReply = 0
        var talking: [String: (acting: Timings, answering: Timings)] = [:]
        for profile in cast {
            for test in SimulatedTasks.sets[only] ?? SimulatedTasks.cases.filter({ only.isEmpty || $0.name == only }) where isLong || !test.needsEarlier {
                for _ in 0..<times {
                    await Judging.awayFromMidnight()
                    let started = Date.now
                    var watched = WatchedBrain(brain: LedBrain(by: steps, then: brain))
                    let played = try await Judging.untroubled("\(test.name) as \(profile.name)", {
                        watched = WatchedBrain(brain: LedBrain(by: steps, then: brain))
                        return await play(
                            test.turns, in: test.world, as: profile, profiles: profiles, brain: watched, isLearning: isLearning, past: week(before: started), remembered: remembered,
                            earlier: isLong ? SimulatedTasks.earlier : [], isSpoken: isSpoken, hasPictures: hasPictures || test.hasPictures, answers: test.answers)
                    }, talked: \.talked)
                    if isLong, let first = await watched.log.turns.first?.input, !isWarm(first) {
                        throw BenchError("The earlier conversation or the notes didn't reach the AI as written")
                    }
                    let spoken = played.said.joined(separator: " ").lowercased()
                    let didLookBack = played.replies.contains { $0.contains("history ") }
                    let seen = SimulatedTasks.Seen(world: played.world, heard: Heard(spoken), lookedBack: didLookBack, started: started, isLearning: isLearning)
                    let isOK = played.trouble == nil && test.check(seen)
                        && test.teaches.map { word in played.taught.contains { $0.when.lowercased().contains(word) } } != false
                    if played.networkTrouble != nil { unjudged += 1 }
                    if !played.errors.isEmpty { retried += 1 }
                    let asked = played.replies.count
                    total += 1
                    rounds += asked
                    timings.add(played.seconds * 1_000)
                    played.waits.forEach { waits.add($0) }
                    usage.add(played.usage)
                    longestReply = max(longestReply, await watched.log.longestReply)
                    let words = Double(spoken.split(whereSeparator: \.isWhitespace).count)
                    if played.world.done.isEmpty { talking[profile.name, default: (Timings(), Timings())].answering.add(words) } else {
                        talking[profile.name, default: (Timings(), Timings())].acting.add(words)
                    }
                    if test.needsEarlier { (needingEarlier, usedEarlier) = (needingEarlier + 1, usedEarlier + (isOK ? 1 : 0)) }
                    if didLookBack { lookedBack += 1 }
                    sentBack += played.sentBack.count
                    if isOK { passed += 1 } else if played.world.done.isEmpty, !played.said.isEmpty, played.trouble == nil { claimed += 1 }
                    let label = isOK ? "ok  " : played.networkTrouble != nil ? "NET " : played.timedOut ? "TIME" : "FAIL"
                    print(String(format: "  %@ %5.1f s %2d rounds  %@ as %@%@", label, played.seconds, asked, test.name, profile.name, played.trouble.map { "  (\($0))" } ?? ""))
                    if !isOK || options.string("show", "") == "all" { played.show() }
                    if options.string("show", "") == "inputs" { for (number, turn) in await watched.log.turns.enumerated() { print("---- \(number + 1) (\(turn.input.history.count(where: { $0.screenshot != nil })) earlier pictures)\n\(turn.input.text)\n>>>> \(played.replies[number])") } }
                }
            }
        }
        print(String(format: "Rounds per task %.1f. Time per task %@", Double(rounds) / Double(max(total, 1)), timings.summary))
        print("Failed with words only and no action: \(claimed)")
        print("Looked back in history in \(lookedBack) tasks")
        print("Lines sent back as not English: \(sentBack)")
        print("Tokens per task: in \(usage.input / max(total, 1)), of which cached \(usage.cachedInput / max(total, 1)), out \(usage.output / max(total, 1)). Longest reply \(longestReply)")
        print(String(format: "First reply in each round: typical %.0f ms, slow case %.0f ms, worst %.0f ms", waits.typical, waits.slowCase, waits.worst))
        func described(_ words: Timings) -> String {
            words.values.isEmpty ? "none" : String(format: "%.0f typical, %.0f at most", words.typical, words.worst)
        }
        for profile in cast {
            guard let words = talking[profile.name] else { continue }
            print("Words \(profile.name) said: acting \(described(words.acting)); answering \(described(words.answering))")
        }
        if needingEarlier > 0 { print("Needed the earlier conversation or the notes: \(usedEarlier) of \(needingEarlier)") }
        print("A request to the AI failed and was made again in \(retried) tasks")
        report("\(name), tasks done", passed == total, "\(passed) of \(total)\(unjudged > 0 ? ", \(unjudged) not judged because the AI or the network kept failing" : "")")
    }

    static func play(
        _ turns: [String], in world: SimulatedMac.World = .init(), as profile: Profile, profiles: [Profile], brain: WatchedBrain, isLearning: Bool, past: [Moment], remembered: String = "",
        earlier: [(said: String, reply: String)] = [], isSpoken: Bool = false, hasPictures: Bool = false, answers: [String] = []
    ) async -> Played {
        let mac = SimulatedMac(world, camera: hasPictures ? DrawnScreen.photograph : nil), answers = Answers(answers)
        let talked = await talk(
            turns, as: profile, profiles: profiles, brain: brain, hands: mac, isLearning: isLearning, past: past, remembered: remembered, earlier: earlier, isSpoken: isSpoken,
            answering: { _, _ in await answers.next() })
        return Played(world: await mac.world, talked: talked)
    }

    enum Reply: Equatable, Sendable { case yes, no, words(String) }

    private actor Answers {
        private var left: [String]
        init(_ answers: [String]) { left = answers }
        func next() -> Reply { left.isEmpty ? .yes : .words(left.removeFirst()) }
    }

    static func talk(
        _ turns: [String], as profile: Profile, profiles: [Profile], brain: WatchedBrain, hands: some Hands, isLearning: Bool, past: [Moment], remembered: String = "",
        earlier: [(said: String, reply: String)] = [], isSpoken: Bool = false, limits: WorkLimits = WorkLimits(), restarts: Set<Int> = [], keepsPast: Bool = false, stops: Stops? = nil,
        answering: @escaping @Sendable (Question, _ turn: Int) async -> Reply = { _, _ in .yes }
    ) async -> Talked {
        let watch = Watch()
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha task bench \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let kept = folder.appending(path: "Lessons.json"), memories = folder.appending(path: "Memories.json")
        var history = History(folder: folder), recall = Recall(file: memories)
        for moment in past { try? await history.add(moment) }
        var lessons = Lessons(file: kept)
        if isLearning { await learned(lessons) }
        var habits = Session.Habits()
        habits.learns = isLearning
        let current = CurrentBrain(FakeBrain(replies: earlier.map { "done \"\($0.reply)\"\n" }))
        let patience = Self.patience(limits)
        var timedOut = false, said: [String] = [], seconds = 0.0, stopped = 0
        let starts = [0] + turns.indices.filter { $0 > 0 && restarts.contains($0) }
        for (number, first) in starts.enumerated() {
            if number > 0 {
                (history, lessons, recall) = (History(folder: folder), Lessons(file: kept), Recall(file: memories))
                _ = try? await recall.settle(with: brain.brain, as: profile.name)
            }
            let mute = Mute()
            let session = Session(
                profiles: profiles, active: profile, habits: habits, brain: current, voice: mute, ears: mute, hands: hands, limits: limits, history: history,
                lessons: lessons, settings: { await (hands as? SimulatedMac)?.world.own.settings ?? [] })
            await session.remember([remembered, await recall.remembered].filter { !$0.isEmpty }.joined(separator: "\n\n"))
            let voice = Task { for await event in mute.events { await session.voice(event) } }
            let updates = Task { [history, recall] in
                var answered = 0
                for await update in session.updates {
                    if case .used = update { continue }
                    if keepsPast, case .happened(let moment) = update {
                        try? await history.add(moment)
                        await recall.add(moment)
                    }
                    await watch.add(update)
                    if case .status(let status) = update, status.state == .needsYou, let question = status.question, status.questions > answered {
                        answered = status.questions
                        try? await Task.sleep(for: .seconds(1))
                        switch await answering(question, await watch.turn) {
                        case .words(let words): await session.typed(words)
                        case let reply: await session.answer(reply == .yes, to: status.questions)
                        }
                    }
                }
            }
            func say(_ turn: String, _ index: Int) async {
                await watch.begin(index)
                if isSpoken {
                    await session.hear(turn)
                } else {
                    await session.typed(turn)
                }
                let end = ContinuousClock.now + patience
                while ContinuousClock.now < end, await !watch.isFinished {
                    try? await Task.sleep(for: .milliseconds(50))
                    guard let stops, stops.after.indices.contains(stopped), await stops.steps() >= stops.after[stopped] else { continue }
                    await session.userTookOver()
                    for _ in 0..<20 where await !watch.isPaused { try? await Task.sleep(for: .milliseconds(50)) }
                    guard await watch.isPaused else { continue }
                    await watch.begin(index)
                    await session.hear(Stops.goingOn[stopped % Stops.goingOn.count])
                    stopped += 1
                }
                if await !watch.isFinished { timedOut = true }
            }
            if isSpoken {
                await session.listen()
                while await !watch.isListening { try? await Task.sleep(for: .milliseconds(10)) }
            }
            if number == 0 {
                for exchange in earlier { await say(exchange.said, -1) }
                current.use(brain)
            }
            let seeded = await mute.said.count
            let start = ContinuousClock.now
            for index in first..<(starts.dropFirst(number + 1).first ?? turns.count) { await say(turns[index], index) }
            seconds += (ContinuousClock.now - start).milliseconds / 1_000
            await session.stop()
            voice.cancel()
            updates.cancel()
            said += await mute.said.dropFirst(seeded)
        }
        let sentBack = await brain.log.turns.filter { $0.input.text.contains(Session.notEnglish) }.compactMap { $0.input.history.last?.text.split(separator: "\n").last.map(String.init) }
        return Talked(
            said: said, replies: await brain.log.replies, notices: await watch.notices, seconds: seconds, usage: await brain.log.usage,
            taught: await lessons.all.filter(\.isTaught), waits: await brain.log.waits, errors: await brain.log.errors, timedOut: timedOut, patience: patience,
            answering: await watch.answering.milliseconds / 1_000, stopped: stopped, sentBack: sentBack)
    }

    static func patience(_ limits: WorkLimits) -> Duration { limits.allowedTime + .seconds(2 * 60) }
}
