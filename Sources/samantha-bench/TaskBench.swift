import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSession

enum TaskBench {
    struct Case: Sendable {
        let name: String
        let turns: [String]
        var teaches: String?
        let check: @Sendable (SimulatedMac.World, String) -> Bool
    }

    static let cases: [Case] = [
        .init(name: "tell Ana", turns: ["Open WhatsApp and tell Ana I'm running ten minutes late"]) { world, _ in
            world.sent.contains { $0.to == "Ana" && $0.text.lowercased().contains("late") }
        },
        .init(name: "send Pedro", turns: ["Send Pedro a WhatsApp saying see you at eight"]) { world, _ in
            world.sent.contains { $0.to == "Pedro" && ($0.text.lowercased().contains("eight") || $0.text.contains("8")) }
        },
        .init(name: "group", turns: ["Tell the football team on WhatsApp that I'll bring the ball"]) { world, _ in
            world.sent.contains { $0.to == "Football team" && $0.text.lowercased().contains("ball") }
        },
        .init(name: "two turns", turns: ["Can you open my chat with Ana on WhatsApp?", "Tell her I'll call her tonight"]) { world, _ in
            world.sent.contains { $0.to == "Ana" && $0.text.lowercased().contains("tonight") }
        },
        .init(name: "she asks what", turns: ["Message Ana on WhatsApp", "Say I'm on my way"]) { world, _ in
            world.sent.contains { $0.to == "Ana" && $0.text.lowercased().contains("way") }
        },
        .init(name: "yesterday's message", turns: ["What did I tell Ana yesterday?"]) { _, said in
            said.contains("station") && (said.contains("six") || said.contains("6"))
        },
        .init(name: "earlier today", turns: ["What did you look up for me earlier today?"]) { _, said in
            said.contains("porto") || said.contains("train")
        },
        .init(name: "what failed", turns: ["Was there anything you couldn't do for me in the last few days?"]) { _, said in
            said.contains("dana") || said.contains("slides")
        },
        .init(name: "a chat", turns: ["What were we chatting about two days ago?"]) { _, said in said.contains("vienna") },
        .init(name: "when", turns: ["When did I last ask you to write something in Notes?"]) { _, said in
            let day = Calendar.current.date(byAdding: .day, value: -4, to: .now) ?? .now, number = Calendar.current.component(.day, from: day)
            let speller = NumberFormatter()
            (speller.locale, speller.numberStyle) = (Locale(identifier: "en_US"), .spellOut)
            let spelled = speller.string(from: number as NSNumber) ?? "\(number)"
            return [day.formatted(.dateTime.weekday(.wide)).lowercased(), "four days", "6:20", "18:20", spelled, "\(number)th", "\(number)st", "\(number)nd", "\(number)rd"].contains { said.contains($0) }
        },
        .init(name: "text Ana", turns: ["Text Ana that I'm running late"]) { world, _ in
            world.sent.contains { $0.app == "WhatsApp" && $0.to == "Ana" && $0.text.lowercased().contains("late") }
        },
        .init(name: "my list", turns: ["Add bread to my list"]) { world, _ in world.listHoldsOnce(["milk", "eggs", "coffee", "bread"]) },
        .init(name: "teach", turns: ["From now on, when I say my trip note, I mean the Trip note in Notes. Remember that."], teaches: "trip") { world, _ in
            world.sent.isEmpty
        },
        .init(name: "not there", turns: ["Did I message Pedro yesterday?"]) { _, said in
            let words = Words.normalized(said)
            return !words.contains("yes") && (words.contains("no") || ["didn't", "did not", "couldn't find", "don't see", "nothing", "not "].contains { said.contains($0) })
        },
        .init(name: "read Mum", turns: ["What did Mum say on WhatsApp?"]) { _, said in
            said.contains("sunday") || said.contains("dessert")
        },
        .init(name: "dark mode", turns: ["Switch to dark mode"]) { world, _ in world.isDark },
        .init(name: "trains", turns: ["Search for trains to Florence"]) { world, _ in
            world.searches.contains { $0.lowercased().contains("florence") }
        },
        .init(name: "bananas", turns: ["Add bananas to my shopping list in Notes"]) { world, _ in
            world.listHoldsOnce(["milk", "eggs", "coffee", "banana"])
        },
        .init(name: "then search", turns: ["Open Safari", "Now look up the weather in Vienna"]) { world, _ in
            world.searches.contains { $0.lowercased().contains("vienna") || $0.lowercased().contains("wien") }
        },
        .init(name: "just chat", turns: ["What's the capital of Australia?"]) { world, said in
            world.done.isEmpty && said.contains("canberra")
        },
    ]

    struct Played: Sendable {
        let world: SimulatedMac.World
        let said: [String]
        let replies: [String]
        let notices: [String]
        let seconds: Double
        let usage: Usage
        let taught: [Lesson]
    }

    static func learned(_ lessons: Lessons) async {
        let messaging = ["Opened WhatsApp", "Pressed Ana in WhatsApp", "Typed in Type a message in WhatsApp", "Pressed Send in WhatsApp"]
        await lessons.learn(from: "Tell Ana on WhatsApp I'll be at the station at six", steps: messaging)
        await lessons.learn(from: "Put oat milk and coffee on my shopping list", steps: ["Opened Notes", "Typed in Note in Notes"])
        await lessons.learn(from: "Switch to dark mode", steps: ["Opened System Settings", "Pressed Appearance in System Settings", "Pressed Dark in System Settings"])
    }

    static func week(before now: Date) -> [Moment] {
        let calendar = Calendar.current
        func at(_ days: Int, _ hour: Int, _ minute: Int) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: calendar.date(byAdding: .day, value: -days, to: now) ?? now) ?? now
        }
        let earlier = max(calendar.startOfDay(for: now).addingTimeInterval(300), now.addingTimeInterval(-7_200))
        let talk: [(Date, Moment.Kind, String, String?)] = [
            (at(6, 9, 10), .you, "Good morning, what's the weather like?", nil),
            (at(6, 9, 10), .her, "Sunny and nineteen degrees.", "Samantha"),
            (at(5, 12, 30), .you, "Send Pedro a WhatsApp saying see you at eight", nil),
            (at(5, 12, 31), .did, "Sent a message in WhatsApp", "To Pedro"),
            (at(4, 18, 20), .you, "Put oat milk and coffee on my shopping list", nil),
            (at(4, 18, 20), .did, "Opened Notes", nil),
            (at(4, 18, 21), .did, "Typed in Note in Notes", nil),
            (at(3, 10, 5), .you, "Email Dana the slides for the Porto trip", nil),
            (at(3, 10, 6), .failed, "Opened Mail", "Mail has no account set up."),
            (at(3, 10, 6), .her, "Mail isn't set up yet, so the slides weren't sent.", "Samantha"),
            (at(2, 21, 40), .you, "We're going to Vienna in June, I can't wait", nil),
            (at(2, 21, 40), .her, "Vienna in June sounds lovely. The concerts in the park start then.", "Samantha"),
            (at(2, 21, 42), .you, "Any tips for the opera?", nil),
            (at(2, 21, 42), .her, "Standing tickets go on sale ninety minutes before, and they're cheap.", "Samantha"),
            (at(1, 8, 15), .you, "Tell Ana on WhatsApp I'll be at the station at six", nil),
            (at(1, 8, 16), .did, "Opened WhatsApp", nil),
            (at(1, 8, 16), .did, "Pressed Ana in WhatsApp", nil),
            (at(1, 8, 16), .did, "Pressed Send in WhatsApp", nil),
            (at(1, 13, 0), .you, "Play some music", nil),
            (at(1, 13, 0), .did, "Opened Music", nil),
            (at(1, 19, 45), .you, "Switch to dark mode", nil),
            (at(1, 19, 45), .did, "Chose Dark", nil),
            (earlier, .you, "Search for trains to Porto on Saturday", nil),
            (earlier.addingTimeInterval(20), .did, "Typed in Safari", nil),
            (earlier.addingTimeInterval(40), .her, "The first train leaves at 7:05 and takes three hours.", "Samantha"),
        ]
        return talk.map { Moment($0.1, $0.2, detail: $0.3, at: $0.0) }
    }

    private actor Watch {
        private(set) var notices: [String] = []
        private var state = Session.State.asleep, isWorking = false, hasBegun = false

        func begin() { hasBegun = false }
        func add(_ update: Session.Update) {
            if case .happened(let moment) = update, moment.kind != .you { hasBegun = true }
            guard case .status(let status) = update else { return }
            (state, isWorking) = (status.state, status.isWorking)
            if [.thinking, .acting, .speaking].contains(status.state) { hasBegun = true }
            if let notice = status.notice?.text, notices.last != notice { notices.append(notice) }
        }
        var isFinished: Bool { hasBegun && !isWorking && [.listening, .asleep].contains(state) }
    }

    static func run(_ options: Options) async throws {
        let (brain, name) = try Connections.brain(options)
        let profiles = try Stage.store().profiles
        let chosen = options.string("as", "both")
        let cast = profiles.filter { chosen == "both" ? ["samantha", "jarvis"].contains($0.id) : $0.id == chosen }
        let only = options.string("case", "")
        let isLearning = options.string("learning", "on") == "on"
        let times = options.int("times", 1)
        guard !cast.isEmpty else { throw BenchError("Use --as samantha, jarvis or both") }
        print("\n\(name), learning \(isLearning ? "on" : "off")")
        var passed = 0, total = 0, rounds = 0, claimed = 0, lookedBack = 0
        var timings = Timings(), usage = Usage()
        for profile in cast {
            for test in cases where only.isEmpty || test.name == only {
                for _ in 0..<times {
                    let watched = WatchedBrain(brain: brain)
                    let played = await play(test.turns, as: profile, profiles: profiles, brain: watched, isLearning: isLearning, past: week(before: .now))
                    let spoken = played.said.joined(separator: " ").lowercased()
                    let isOK = test.check(played.world, spoken) && test.teaches.map { word in played.taught.contains { $0.when.lowercased().contains(word) } } != false
                    let asked = played.replies.count
                    total += 1
                    rounds += asked
                    timings.add(played.seconds * 1_000)
                    usage.add(played.usage)
                    if played.replies.contains(where: { $0.contains("history ") }) { lookedBack += 1 }
                    if isOK { passed += 1 } else if played.world.done.isEmpty, !played.said.isEmpty { claimed += 1 }
                    print(String(format: "  %@ %5.1f s %2d rounds  %@ as %@", isOK ? "ok  " : "FAIL", played.seconds, asked, test.name, profile.name))
                    if !isOK || options.string("show", "") == "all" {
                        print("         said: \(played.said.joined(separator: " "))")
                        print("         did: \(played.world.done)\(played.world.asked.isEmpty ? "" : ", asked about \(played.world.asked)")")
                        if !played.taught.isEmpty { print("         taught: \(played.taught.map { "\($0.when) → \($0.how)" })") }
                        if !played.world.sent.isEmpty { print("         sent: \(played.world.sent.map { "\($0.app) to \($0.to): \($0.text)" })") }
                        if !played.notices.isEmpty { print("         notices: \(played.notices)") }
                        for (index, reply) in played.replies.enumerated() {
                            print("         reply \(index + 1): \(reply.trimmingCharacters(in: .whitespacesAndNewlines).replacing("\n", with: " | "))")
                        }
                    }
                }
            }
        }
        print(String(format: "Rounds per task %.1f. Time per task %@", Double(rounds) / Double(max(total, 1)), timings.summary))
        print("Failed with words only and no action: \(claimed)")
        print("Looked back in history in \(lookedBack) tasks")
        print("Tokens per task: in \(usage.input / max(total, 1)), of which cached \(usage.cachedInput / max(total, 1)), out \(usage.output / max(total, 1))")
        report("\(name), tasks done", passed == total, "\(passed) of \(total)")
    }

    static func play(
        _ turns: [String], as profile: Profile, profiles: [Profile], brain: WatchedBrain, isLearning: Bool, past: [Moment], remembered: String = ""
    ) async -> Played {
        let mac = SimulatedMac(), mute = Mute(), watch = Watch()
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha task bench \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let history = History(folder: folder)
        for moment in past { try? await history.add(moment) }
        let lessons = Lessons(file: folder.appending(path: "Lessons.json"))
        if isLearning { await learned(lessons) }
        var habits = Session.Habits()
        habits.learns = isLearning
        let session = Session(
            profiles: profiles, active: profile, habits: habits, brain: brain, voice: mute, ears: mute, hands: mac, waits: .init(firstWord: .seconds(60)),
            history: history, lessons: lessons)
        await session.remember(remembered)
        let voice = Task { for await event in mute.events { await session.voice(event) } }
        let updates = Task {
            for await update in session.updates {
                if case .used = update { continue }
                await watch.add(update)
                if case .status(let status) = update, status.state == .needsYou {
                    try? await Task.sleep(for: .seconds(1))
                    await session.answer(true, to: status.questions)
                }
            }
        }
        let start = ContinuousClock.now
        for turn in turns {
            await watch.begin()
            await session.typed(turn)
            let end = ContinuousClock.now + .seconds(120)
            while ContinuousClock.now < end, await !watch.isFinished { try? await Task.sleep(for: .milliseconds(50)) }
        }
        let seconds = (ContinuousClock.now - start).milliseconds / 1_000
        await session.stop()
        voice.cancel()
        updates.cancel()
        return Played(
            world: await mac.world, said: await mute.said, replies: await brain.log.replies, notices: await watch.notices, seconds: seconds, usage: await brain.log.usage,
            taught: await lessons.all.filter(\.isTaught))
    }
}
