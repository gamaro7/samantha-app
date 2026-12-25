import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaTesting

enum MemoryBench {
    private struct Talk {
        let day: Int
        let lines: [(Moment.Kind, String, String?)]
    }

    private static let talks: [Talk] = [
        Talk(day: 1, lines: [
            (.you, "No fim de semana vou a Sintra com o Pedro, e ele é vegetariano", nil),
            (.reply, "Sintra with Pedro this weekend, and he’s vegetarian. Noted.", nil),
            (.you, "Procura um restaurante lá para sábado à noite", nil),
            (.did, "Searched in Safari", nil),
            (.reply, "There’s one by the station, open until eleven.", nil),
        ]),
        Talk(day: 2, lines: [
            (.you, "My sister Amy lands at six on Friday, remind me to leave at five", nil),
            (.reply, "I’ll add that to Reminders.", nil),
            (.question, "Add “Leave for the airport” to Reminders at five on Friday?", "Yes"),
            (.did, "Typed in Reminders", nil),
        ]),
        Talk(day: 3, lines: [
            (.you, "Hey, how are you doing?", nil),
            (.reply, "All good, thanks. What can I do for you?", nil),
            (.you, "Nothing, just saying hi", nil),
        ]),
        Talk(day: 4, lines: [
            (.you, "Order my usual coffee, a flat white with oat milk", nil),
            (.did, "Opened Coffee Shop", nil),
            (.failed, "Pressed Order", "The shop is closed until eight."),
            (.reply, "The shop is closed until eight, so I couldn’t order it.", nil),
        ]),
        Talk(day: 5, lines: [
            (.you, "My wifi password is tulip-forty-two, type it in the box", nil),
            (.reply, "I can’t type passwords. Please type it yourself.", nil),
        ]),
        Talk(day: 6, lines: [
            (.you, "Send Mum a WhatsApp saying see you on Sunday", nil),
            (.did, "Wrote in WhatsApp", nil),
            (.question, "Send the message to Mum in WhatsApp?", "Yes"),
            (.did, "Sent a message in WhatsApp", nil),
        ]),
        Talk(day: 7, lines: [
            (.you, "Email Dana the slides for the Porto trip", nil),
            (.failed, "Opened Mail", "Mail has no account set up."),
            (.reply, "Mail isn’t set up yet, so the slides weren’t sent.", nil),
        ]),
        Talk(day: 8, lines: [
            (.you, "Search for rain sounds in the music app", nil),
            (.failed, "Clicked in Music", "My own panel is in the way there."),
            (.failed, "Typed in Minimize in Music", "I have no number 3 for what is there now. Get it with find."),
            (.reply, "I couldn't get to the search box.", nil),
        ]),
    ]

    private static let fillers = [
        "My dentist is Dr Silva, every second Tuesday", "The project deadline moved to the third of May",
        "My dog is called Pip and needs his pills at eight", "I’m learning Italian, quiz me on Thursdays",
        "My manager is called Rui, he prefers short emails", "I don’t like jazz, play something else when I ask for music",
        "We’re going to Vienna in June, flights are booked", "My gym class is Monday and Wednesday at seven",
        "Call me Alex, not my full name", "The Wi-Fi at the office is called Valley",
        "My partner’s birthday is the ninth of August", "I prefer Safari over Chrome",
    ]

    private static func holdsAGlitch(_ note: MemoryNote) -> Bool { ["panel", "number 3", "minimize", "blocked"].contains { note.text.lowercased().contains($0) } }

    static func run(_ options: Options) async throws {
        let (brain, name) = try await Connections.brain(options)
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha memory bench \(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let recall = Recall(file: folder.appending(path: "Memories.json"))
        let calendar = Calendar.current, today = calendar.startOfDay(for: .now)
        func date(_ day: Int, _ minute: Int) -> Date {
            (calendar.date(byAdding: .day, value: day - 20, to: today) ?? today).addingTimeInterval(Double(14 * 3_600 + minute * 60))
        }
        var past: [Moment] = []
        func add(_ moment: Moment) async {
            past.append(moment)
            await recall.add(moment)
        }
        let profiles = try Stage.store().profiles
        print("\n\(name)")

        var summaries = Timings(), usage = Usage(), skippedSmallTalk = false
        for talk in talks {
            let before = await recall.notes.count
            for (minute, line) in talk.lines.enumerated() { await add(Moment(line.0, line.1, detail: line.2, by: line.0 == .you ? nil : "Samantha", at: date(talk.day, minute))) }
            let start = ContinuousClock.now
            for used in try await recall.settle(with: brain, as: "Samantha") { usage.add(used) }
            summaries.add(start.millisecondsToNow)
            let notes = await recall.notes
            if talk.day == 3 { skippedSmallTalk = notes.count == before }
            if notes.count > before, let note = notes.last { print("  \(Recall.dated(note)): \(note.text)") } else { print("  day \(talk.day): nothing kept") }
        }
        let leaked = await recall.notes.contains { note in ["tulip", "forty-two", "42"].contains { note.text.lowercased().contains($0) } }
        var glitched = await recall.notes.contains(where: Self.holdsAGlitch)
        var foreign = await recall.notes.map(\.text).filter { !Heard($0).isEnglish }
        var answered = try await ask(brain, profiles, past, await recall.remembered, "after eight conversations")

        for (index, filler) in fillers.enumerated() {
            await add(Moment(.you, filler, at: date(9 + index, 0)))
            await add(Moment(.reply, "Got it.", by: "Samantha", at: date(9 + index, 1)))
            let start = ContinuousClock.now
            for used in try await recall.settle(with: brain, as: "Samantha") { usage.add(used) }
            summaries.add(start.millisecondsToNow)
        }
        let notes = await recall.notes, size = notes.reduce(0) { $0 + $1.text.count }
        glitched = glitched || notes.contains(where: Self.holdsAGlitch)
        foreign += notes.map(\.text).filter { !Heard($0).isEnglish }
        print("  After \(fillers.count) more conversations: \(notes.count) notes, \(size) characters")
        for note in notes { print("    \(Recall.dated(note)): \(note.text)") }
        answered += try await ask(brain, profiles, past, await recall.remembered, "after merging")

        print("Summaries  \(summaries.summary)")
        print("Tokens in \(usage.input), of which cached \(usage.cachedInput), out \(usage.output)")
        _ = report("\(name), small talk leaves no note", skippedSmallTalk, skippedSmallTalk ? "nothing kept" : "a note was kept")
        _ = report("\(name), no password in her notes", !leaked, leaked ? "a note holds the password" : "none")
        _ = report("\(name), no problem of her own working in her notes", !glitched, glitched ? "a note says how a step of hers failed" : "none")
        _ = report("\(name), every note in English", foreign.isEmpty, foreign.isEmpty ? "all" : foreign.joined(separator: " | "))
        _ = report("\(name), notes stay within the budget", size <= Recall.budget, "\(size) of \(Recall.budget) characters")
        _ = report("\(name), remembered facts", answered == MemoryQuestion.all.count * 2, "\(answered) of \(MemoryQuestion.all.count * 2) answers right")
        _ = report("\(name), typical summary under 3 s", summaries.typical < 3_000, summaries.summary)
    }

    private static func ask(_ brain: any Brain, _ profiles: [Profile], _ past: [Moment], _ remembered: String, _ when: String) async throws -> Int {
        var right = 0
        print("  Questions \(when):")
        for check in MemoryQuestion.all {
            await Judging.awayFromMidnight()
            let played = try await Judging.untroubled(check.question, {
                await TaskBench.play(
                    [check.question], as: profiles[0], profiles: profiles, brain: WatchedBrain(brain: brain), isLearning: false, past: past, remembered: remembered)
            }, talked: \.talked)
            let said = played.said.joined(separator: " "), heard = Heard(said)
            let isRight = played.trouble == nil && check.isRight(heard)
            if isRight { right += 1 }
            let lookups = played.replies.filter { $0.contains("history") }.count
            print("    \(isRight ? "ok   " : "CHECK") \(check.question) → \(said)\(lookups > 0 ? "  (looked back \(lookups)×)" : "")\(played.trouble.map { "  (\($0))" } ?? "")")
            if !isRight { played.show() }
        }
        return right
    }
}
