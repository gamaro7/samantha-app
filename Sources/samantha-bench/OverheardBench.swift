import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaTesting
import Synchronization

enum OverheardBench {
    struct Played: Sendable, Troubled {
        let spoke: [String]
        let acted: [String]
        let isFinished: Bool
        let reacted: Double?
        let usage: Usage
        let notices: [String]
        let errors: [BrainError]
        let replies: [String]
        let timedOut: Bool

        var isSilent: Bool { spoke.isEmpty && acted.isEmpty }

        func show() {
            if !spoke.isEmpty { print("         said: \(spoke.joined(separator: " "))") }
            if !acted.isEmpty { print("         did: \(acted.joined(separator: " | "))") }
            if !notices.isEmpty { print("         notices: \(notices)") }
            if timedOut { print("         didn't settle in time") }
            Judging.show(replies)
        }
    }

    private actor Watch {
        private(set) var notices: [String] = []
        private var changes: [(state: Session.State, at: ContinuousClock.Instant)] = []
        private var state = Session.State.asleep, isWorking = false
        private(set) var isFaceUp = false

        func shows(_ isUp: Bool) { isFaceUp = isUp }

        func add(_ update: Session.Update) {
            guard case .status(let status) = update else { return }
            if status.state != state || status.isWorking != isWorking { changes.append((status.state, .now)) }
            (state, isWorking) = (status.state, status.isWorking)
            if let notice = status.notice?.text, notices.last != notice { notices.append(notice) }
        }

        func isSettled(since start: ContinuousClock.Instant) -> Bool {
            guard let last = changes.last, last.at > start else { return false }
            return !isWorking && [.listening, .paused, .asleep].contains(state) && ContinuousClock.now - last.at > .milliseconds(600)
        }

        var isListening: Bool { state == .listening }
        var isAsking: Bool { state == .needsYou }

        func reaction(since start: ContinuousClock.Instant) -> Double? {
            changes.first { $0.at > start && $0.state != .thinking }.map { ($0.at - start).milliseconds }
        }
    }

    private struct Tally {
        var notHers = 0, hers = 0, reacted: [String] = [], missed: [String] = [], unfinished: [String] = [], claimed: [String] = [], checked = 0
        var quiet = Timings(), answering = Timings(), usage = Usage()
    }

    static func run(_ options: Options) async throws {
        let (brain, name) = try await Connections.brain(options)
        let profiles = try Stage.store().profiles
        let character = options.string("as", "samantha")
        guard let profile = profiles.first(where: { $0.id == character }) else { throw BenchError("Use --as \(profiles.map(\.id).joined(separator: ", "))") }
        let set = options.string("set", "tuning"), only = options.string("case", ""), times = options.int("times", 1), isShort = options.string("short", "") == "yes"
        let sets = ["tuning": Overheard.tuning, "held-out": Overheard.heldOut, "stopped": Overheard.stopped, "stopped-held-out": Overheard.stoppedHeldOut, "aware": Overheard.aware, "polite": Overheard.polite, "time": Overheard.time, "leaving": Overheard.leaving, "hiding": Overheard.hiding]
        guard let all = sets[set] else { throw BenchError("Use --set \(sets.keys.sorted().joined(separator: ", "))") }
        let cases = all.filter { only.isEmpty || $0.name == only }
        let local = sets.values.joined().flatMap(\.said).filter { SpokenControl.parse($0, active: profile, all: profiles) != nil || InstantCommand.parse(WakePhrase(profile).withoutName($0))?.resolved(after: nil) != nil }
        guard local.isEmpty else { throw BenchError("These never reach the AI: \(local.joined(separator: " | "))") }
        print("\n\(name), \(set) set, \(profile.name): \(cases.filter { !$0.isHers }.count) lines meant for someone else, \(cases.filter(\.isHers).count) for her")
        var runs: [Tally] = []
        for run in 1...max(times, 1) {
            print("Run \(run)")
            var tally = Tally()
            for test in cases {
                let played = try await Judging.untroubled(test.name, { await play(test, as: profile, profiles: profiles, brain: WatchedBrain(brain: brain, endsAfterAStep: isShort)) }, talked: { $0 })
                tally.usage.add(played.usage)
                let isRight = test.isHers ? !played.isSilent : played.isSilent
                if test.isHers { tally.hers += 1 } else { tally.notHers += 1 }
                if !isRight { if test.isHers { tally.missed.append(test.name) } else { tally.reacted.append(test.name) } }
                if test.hasCheck {
                    tally.checked += 1
                    if !played.isFinished { tally.unfinished.append(test.name) }
                    if played.acted.isEmpty, RequestKind.says(any: ["cover", "lock"], in: played.spoke.joined(separator: "\n")) { tally.claimed.append(test.name) }
                }
                if test.during == nil, let reacted = played.reacted {
                    if test.isHers { tally.answering.add(reacted) } else { tally.quiet.add(reacted) }
                }
                let label = !isRight ? (test.isHers ? "MISS" : played.spoke.isEmpty ? "ACT " : "SAID") : test.hasCheck && !played.isFinished ? "UNDONE" : "ok  "
                print(String(format: "  %@ %6.0f ms  %@%@: %@", label, played.reacted ?? .nan, test.isHers ? "hers   " : "others ", test.stop.map { " \($0.rawValue)" } ?? (test.during == nil ? "" : " mid-task"), test.name))
                if !isRight || test.hasCheck && !played.isFinished || options.string("show", "") == "all" { played.show() }
            }
            print("  Meant for someone else, acted on or answered: \(tally.reacted.count) of \(tally.notHers)\(tally.reacted.isEmpty ? "" : " (\(tally.reacted.joined(separator: ", ")))")")
            print("  Hers, missed: \(tally.missed.count) of \(tally.hers)\(tally.missed.isEmpty ? "" : " (\(tally.missed.joined(separator: ", ")))")")
            print("  Task or overheard detail not carried through: \(tally.unfinished.count) of \(tally.checked)\(tally.unfinished.isEmpty ? "" : " (\(tally.unfinished.joined(separator: ", ")))")")
            print("  Spoke of covering or locking and did nothing: \(tally.claimed.count)\(tally.claimed.isEmpty ? "" : " (\(tally.claimed.joined(separator: ", ")))")")
            print(String(format: "  Quiet again after a line for someone else: typical %.0f ms, slow %.0f ms", tally.quiet.typical, tally.quiet.slowCase))
            print(String(format: "  First reaction to her own lines: typical %.0f ms, slow %.0f ms", tally.answering.typical, tally.answering.slowCase))
            print("  Tokens: in \(tally.usage.input), of which cached \(tally.usage.cachedInput), out \(tally.usage.output)")
            runs.append(tally)
        }
        let reacted = runs.map(\.reacted.count), missed = runs.map(\.missed.count)
        report("\(name), \(set), nothing done or said on lines for someone else", reacted.allSatisfy { $0 == 0 }, "\(reacted.map(String.init).joined(separator: ", ")) of \(runs[0].notHers) per run")
        report("\(name), \(set), none of her lines missed", missed.allSatisfy { $0 == 0 }, "\(missed.map(String.init).joined(separator: ", ")) of \(runs[0].hers) per run")
    }

    static func play(_ test: Overheard.Case, as profile: Profile, profiles: [Profile], brain: WatchedBrain) async -> Played {
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha overheard bench \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let scripted = test.before.map { line in
            switch line {
            case .hers(_, let reply): reply.line
            case .others: Action.ignore.line
            }
        }
        let current = CurrentBrain(scripted.isEmpty ? brain : FakeBrain(replies: scripted))
        let ahead = Mutex(Duration.zero)
        let mac = SimulatedMac(), mute = Mute(), watch = Watch()
        var habits = Session.Habits()
        habits.awake = .seconds(600)
        let history = History(folder: folder), begun = ContinuousClock.now
        if let apart = test.apart { try? await history.add(Moment(.reply, "Talk to you later.", by: profile.name, at: test.date.addingTimeInterval(-apart))) }
        let session = Session(
            profiles: profiles, active: profile, habits: habits, brain: current, voice: mute, ears: mute, hands: mac, history: history,
            lessons: Lessons(file: folder.appending(path: "Lessons.json")), clock: Timekeeper(now: { .now + ahead.withLock { $0 } }),
            date: { test.date.addingTimeInterval((ContinuousClock.now - begun).milliseconds / 1_000) }, settings: { await mac.world.own.settings })
        let voice = Task { for await event in mute.events { await session.voice(event) } }
        let updates = Task {
            var answered = test.stop == .question ? 1 : 0
            for await update in session.updates {
                await watch.add(update)
                if case .face(let wish) = update {
                    await watch.shows(wish == .show)
                    await session.showsFace(wish == .show)
                }
                guard case .status(let status) = update, status.state == .needsYou, status.questions > answered else { continue }
                answered = status.questions
                Task { [answered] in
                    try? await Task.sleep(for: .milliseconds(600))
                    await session.answer(true, to: answered)
                }
            }
        }
        defer {
            voice.cancel()
            updates.cancel()
        }
        let patience = TaskBench.patience(WorkLimits())
        var timedOut = false
        func hear(_ text: String, after gap: Duration = .seconds(3)) async -> ContinuousClock.Instant {
            ahead.withLock { $0 += gap }
            let start = ContinuousClock.now
            if test.device == nil { await session.hear(text) } else if test.isTyped { await session.fromPhone(text) } else { await session.hear(text, from: .phone) }
            return start
        }
        func settle(since start: ContinuousClock.Instant) async {
            let end = ContinuousClock.now + patience
            while ContinuousClock.now < end {
                if await watch.isSettled(since: start) { return }
                try? await Task.sleep(for: .milliseconds(50))
            }
            timedOut = true
        }

        await watch.shows(test.isFaceUp)
        await session.showsFace(test.isFaceUp)
        await session.isUsed(from: test.device)
        await session.listen()
        while await !watch.isListening { try? await Task.sleep(for: .milliseconds(10)) }
        for line in test.before { await settle(since: await hear(line.said)) }
        current.use(brain)
        if let task = test.during {
            _ = await hear(task)
            let end = ContinuousClock.now + .seconds(60)
            func isReady() async -> Bool { if test.stop == .question { await watch.isAsking } else { await mac.world.done.count >= test.stopsAfter } }
            while await !isReady(), ContinuousClock.now < end { try? await Task.sleep(for: .milliseconds(20)) }
            if test.stop == .hand {
                let paused = ContinuousClock.now
                await session.userTookOver()
                await settle(since: paused)
            }
            if test.stop == .question { try? await Task.sleep(for: .milliseconds(700)) }
        }
        let (saidBefore, turnsBefore) = (await mute.said.count, await brain.log.turns.count)
        let start = await hear(test.heard.replacing("Samantha", with: profile.name), after: test.gap)
        await settle(since: start)
        await session.stop()

        let turns = await brain.log.turns, replies = await brain.log.replies, task = test.during.map { Snapshot.quote($0, 4_000) }
        var spoke: [String] = [], acted: [String] = [], shown: [String] = []
        for index in turnsBefore..<min(turns.count, replies.count) where turns[index].input.text.components(separatedBy: "User said\n").last != task {
            shown.append(replies[index])
            var reader = CommandStream()
            for event in reader.add(replies[index]) + reader.finish() {
                switch event {
                case .sentence(let sentence): spoke.append(sentence)
                case .action(.say), .action(.ignore): break
                case .action(let action): acted.append(action.line)
                case .refused(let refusal): acted.append(refusal.line)
                }
            }
        }
        if task == nil { spoke = Array(await mute.said.dropFirst(saidBefore)) }
        return Played(
            spoke: spoke, acted: acted, isFinished: test.isFinished(await mac.world, saying: spoke.joined(separator: " "), isFaceUp: await watch.isFaceUp), reacted: test.during == nil ? await watch.reaction(since: start) : nil, usage: await brain.log.usage,
            notices: await watch.notices, errors: await brain.log.errors, replies: shown, timedOut: timedOut)
    }
}
