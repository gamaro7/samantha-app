import Foundation
import SamanthaBrain
import SamanthaCore
import Testing

@testable import SamanthaSession

private struct Folder: ~Copyable {
    let url = FileManager.default.temporaryDirectory.appending(path: "samantha memory \(UUID().uuidString)", directoryHint: .isDirectory)
    deinit { try? FileManager.default.removeItem(at: url) }
}

private actor Writer: Brain {
    private var replies: [String]
    private(set) var asked: [TurnInput] = []
    private let failure: BrainError?

    init(_ replies: [String], failure: BrainError? = nil) { (self.replies, self.failure) = (replies, failure) }

    func prepare(instructions: String, tools: Toolset?) async throws {}
    func interrupt() async {}

    nonisolated func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    let reply = try await self.next(input)
                    continuation.yield(.text(reply))
                    continuation.yield(.usage(Usage(input: 100, output: 20)))
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
        }
    }

    private func next(_ input: TurnInput) throws -> String {
        asked.append(input)
        if let failure { throw failure }
        return replies.isEmpty ? "NOTHING" : replies.removeFirst()
    }
}

private let calendar = Calendar(identifier: .gregorian)

private func day(_ day: Int, _ hour: Int = 12, minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
}

@Suite struct LessonsTests {
    @Test func whatWorkedIsKeptOnceAndWhatWasTaughtWins() async throws {
        let folder = Folder(), lessons = Lessons(file: folder.url.appending(path: "Lessons.json"))
        await lessons.learn(from: "Tell Ana on WhatsApp I'm late", steps: ["Opened WhatsApp", "Pressed Ana in WhatsApp", "Pressed Send in WhatsApp"], at: day(2))
        await lessons.learn(from: "Tell Ana on WhatsApp I'm home", steps: ["Opened WhatsApp", "Pressed Ana in WhatsApp", "Pressed Send in WhatsApp"], at: day(3))
        await lessons.learn(from: "Play some jazz", steps: ["Opened Music"], at: day(3))
        #expect(await Set(lessons.all.filter { !$0.isTaught }.map(\.when)) == ["Tell Ana on WhatsApp I'm home", "Play some jazz"], "The same steps are kept once, with the newest words")
        await lessons.teach(when: "text Ana", how: "use Messages", at: day(4))
        await lessons.teach(when: "Text Ana", how: "use WhatsApp", at: day(5))
        let fitting = await lessons.fitting("Text Ana that I'm running late")
        #expect(fitting.map(\.how) == ["use WhatsApp", "Opened WhatsApp, Pressed Ana in WhatsApp, Pressed Send in WhatsApp"])
        #expect(Lessons.written(fitting).hasPrefix(#""Text Ana": use WhatsApp (taught by the user)"#))
        #expect(await lessons.fitting("What's the weather?").isEmpty)
        let reopened = Lessons(file: folder.url.appending(path: "Lessons.json"))
        let kept = await lessons.all
        #expect(await reopened.all == kept)
    }

    @Test func learnedWaysAreCappedButTaughtOnesStay() async {
        let folder = Folder(), lessons = Lessons(file: folder.url.appending(path: "Lessons.json"))
        await lessons.teach(when: "my list", how: "the Shopping note in Notes", at: day(1))
        for index in 0...Lessons.learnedKept { await lessons.learn(from: "Request \(index)", steps: ["Step \(index)"], at: day(2).addingTimeInterval(Double(index))) }
        let all = await lessons.all
        #expect(all.count == Lessons.learnedKept + 1 && all.contains { $0.isTaught } && !all.contains { $0.when == "Request 0" })
    }

    @Test func aChangeMakesItTaughtAndForgettingRemovesIt() async throws {
        let folder = Folder(), lessons = Lessons(file: folder.url.appending(path: "Lessons.json"))
        await lessons.learn(from: "Play some jazz", steps: ["Opened Music"])
        let id = try #require(await lessons.all.first?.id)
        await lessons.change(id, when: "play jazz", how: "Spotify, the Jazz playlist")
        let changed = try #require(await lessons.all.first)
        #expect([changed.when, changed.how] == ["play jazz", "Spotify, the Jazz playlist"] && changed.isTaught)
        await lessons.forget(id)
        #expect(await lessons.all.isEmpty)
    }
}

@Suite struct HistoryTests {
    @Test func momentsComeBackByDayNewestFirst() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.you, "Open WhatsApp", at: day(2, 9)))
        try await history.add(Moment(.did, "Opened WhatsApp", at: day(2, 9, minute: 1)))
        try await history.add(Moment(.you, "What time is it?", at: day(3, 23, minute: 59)))
        try await history.add(Moment(.her, "It’s midnight.", detail: "Samantha", at: day(4, 0)))
        let days = await history.days()
        #expect(days.map { calendar.component(.day, from: $0.date) } == [4, 3, 2])
        #expect(days[2].moments.map(\.text) == ["Opened WhatsApp", "Open WhatsApp"])
        #expect(days[0].moments.first?.detail == "Samantha")
    }

    @Test func searchFindsEveryWordInTextOrDetail() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.you, "Send Maria the photos", at: day(2)))
        try await history.add(Moment(.failed, "Sent a message in WhatsApp", detail: "Maria isn’t in your chats", at: day(2, 13)))
        try await history.add(Moment(.you, "Play some jazz", at: day(3)))
        #expect(await history.days(matching: "maria").first?.moments.count == 2)
        #expect(await history.days(matching: "WHATSAPP chats").first?.moments.map(\.kind) == [.failed])
        #expect(await history.days(matching: "jazz maria").isEmpty)
    }

    @Test func aTimeSpanGivesMomentsOldestFirst() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.you, "Tell Ana I’m late", at: day(3, 9)))
        try await history.add(Moment(.did, "Sent a message in WhatsApp", detail: "To Ana", at: day(3, 9, minute: 1)))
        try await history.add(Moment(.you, "Remind me about the café", at: day(3, 23, minute: 30)))
        try await history.add(Moment(.you, "Good morning", at: day(4, 7)))
        try await history.add(Moment(.you, "Tell Ana I’m here", at: day(5, 8)))
        let third = try #require(LocalTime.span(from: "2026-03-03", to: "2026-03-03", calendar: calendar))
        #expect(await history.moments(in: third).map(\.text) == ["Tell Ana I’m late", "Sent a message in WhatsApp", "Remind me about the café"])
        let night = try #require(LocalTime.span(from: "2026-03-03T23:00", to: "2026-03-04T07:00", calendar: calendar))
        #expect(await history.moments(in: night).map(\.text) == ["Remind me about the café", "Good morning"])
        let week = try #require(LocalTime.span(from: "2026-03-01", to: "2026-03-07", calendar: calendar))
        #expect(await history.moments(in: week, matching: "ana").map(\.text) == ["Tell Ana I’m late", "Sent a message in WhatsApp", "Tell Ana I’m here"])
        #expect(await history.moments(in: week, matching: "CAFE i'm").isEmpty)
        #expect(await history.moments(in: week, matching: "cafe remind").count == 1)
    }

    @Test func troublesNameWhatWasAsked() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.you, "Tell Ana in Messages I'm here", at: day(3, 9)))
        try await history.add(Moment(.did, "Opened Messages", at: day(3, 9)))
        try await history.add(Moment(.failed, "Pressed Ana in Messages", detail: "Ana isn't in your chats", at: day(3, 9, minute: 1)))
        try await history.add(Moment(.you, "Play some jazz", at: day(3, 10)))
        try await history.add(Moment(.did, "Opened Music", at: day(3, 10)))
        let week = try #require(LocalTime.span(from: "2026-03-01", to: "2026-03-07", calendar: calendar))
        let troubles = await history.troubles(in: week)
        #expect(troubles.map(\.said) == ["Tell Ana in Messages I'm here"])
        #expect(troubles.first?.step == "Pressed Ana in Messages" && troubles.first?.problem == "Ana isn't in your chats")
    }

    @Test func aLimitStopsAtThatManyDays() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        for date in 1...9 { try await history.add(Moment(.you, "Day \(date)", at: day(date))) }
        #expect(await history.days(limit: 3).map { $0.moments[0].text } == ["Day 9", "Day 8", "Day 7"])
    }

    @Test func olderDaysAreDeletedAndOffDeletesAll() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        for date in [1, 20, 24, 25] { try await history.add(Moment(.you, "Day \(date)", at: day(date))) }
        await history.keep(days: 7, now: day(25, 18))
        #expect(await history.days().map { $0.moments[0].text } == ["Day 25", "Day 24", "Day 20"])
        await history.keep(days: 0, now: day(25, 18))
        #expect(await history.days().isEmpty)
    }

    @Test func onlyTheUserCanReadIt() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.you, "Hello", at: day(2)))
        let manager = FileManager.default
        let file = try #require(manager.contentsOfDirectory(at: folder.url, includingPropertiesForKeys: nil).first)
        #expect(file.lastPathComponent == "2026-03-02.jsonl")
        #expect(try manager.attributesOfItem(atPath: file.path(percentEncoded: false))[.posixPermissions] as? Int == 0o600)
        #expect(try manager.attributesOfItem(atPath: folder.url.path(percentEncoded: false))[.posixPermissions] as? Int == 0o700)
    }

    @Test func aDamagedLineCostsOnlyThatLine() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.you, "First", at: day(2, 9)))
        let file = folder.url.appending(path: "2026-03-02.jsonl")
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"half a line\n".utf8))
        try handle.close()
        try await history.add(Moment(.you, "Second", at: day(2, 10)))
        try "not history".write(to: folder.url.appending(path: "notes.txt"), atomically: true, encoding: .utf8)
        #expect(await history.days().first?.moments.map(\.text) == ["Second", "First"])
    }

    @Test func clearingRemovesEverything() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.you, "Hello", at: day(2)))
        try await history.clear()
        #expect(await history.days().isEmpty)
        try await history.add(Moment(.you, "Again", at: day(3)))
        #expect(await history.days().count == 1)
    }
}

@Suite struct RecallTests {
    private func conversation(_ recall: Recall, on date: Int) async {
        await recall.add(Moment(.you, "My sister Ana lands at six, remind me to leave at five", at: day(date, 14)))
        await recall.add(Moment(.her, "I’ll remind you at five.", detail: "Samantha", at: day(date, 14, minute: 1)))
        await recall.add(Moment(.question, "Add “Leave for Ana” to Reminders?", detail: "Yes", at: day(date, 14, minute: 1)))
        await recall.add(Moment(.did, "Typed in Reminders", at: day(date, 14, minute: 2)))
    }

    @Test func aConversationBecomesOneDatedNote() async throws {
        let folder = Folder(), file = folder.url.appending(path: "Memories.json")
        let recall = Recall(file: file), writer = Writer(["The user's sister Ana lands at six. Added a reminder to leave at five."])
        await conversation(recall, on: 2)
        #expect(await recall.hasWaiting)
        let spent = try await recall.settle(with: writer, as: "Samantha")
        #expect(spent.count == 1)
        #expect(await recall.notes.map(\.text) == ["The user's sister Ana lands at six. Added a reminder to leave at five."])
        #expect(await !recall.hasWaiting)
        let sent = try #require(await writer.asked.first)
        #expect(sent.text.contains("The user: My sister Ana lands at six"))
        #expect(sent.text.contains("Samantha: I’ll remind you at five."))
        #expect(sent.text.contains("Samantha asked: Add “Leave for Ana” to Reminders? The user: Yes"))
        #expect(sent.text.contains("Samantha did: Typed in Reminders"))
        #expect(sent.instructions.contains("Never write passwords"))
        #expect(await recall.remembered.contains("Ana lands at six"))
        #expect(await Recall(file: file).notes == recall.notes)
    }

    @Test func smallTalkLeavesNoNote() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json"))
        await recall.add(Moment(.you, "Hey, how are you?", at: day(2)))
        await recall.add(Moment(.her, "Good, thanks!", at: day(2)))
        _ = try await recall.settle(with: Writer(["Nothing worth remembering in this one, just a greeting."]), as: "Samantha")
        #expect(await recall.notes.isEmpty)
        #expect(await !recall.hasWaiting)
        #expect(await recall.remembered.isEmpty)
    }

    @Test func onlyANoteThatBeginsWithNothingCountsAsNothing() {
        #expect(Recall.isNothing("NOTHING"))
        #expect(Recall.isNothing("  nothing."))
        #expect(Recall.isNothing(""))
        #expect(!Recall.isNothing("The user has nothing planned for Friday."))
    }

    @Test func herOwnWordsAloneAreNotWorthAsking() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json")), writer = Writer([])
        await recall.add(Moment(.her, "Hi, I’m Samantha.", at: day(2)))
        #expect(try await recall.settle(with: writer, as: "Samantha").isEmpty)
        #expect(await writer.asked.isEmpty)
    }

    @Test func aFailedSummaryKeepsTheConversationForLater() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json"))
        await conversation(recall, on: 2)
        await #expect(throws: BrainError.self) { try await recall.settle(with: Writer([], failure: .offline), as: "Samantha") }
        #expect(await recall.hasWaiting)
        _ = try await recall.settle(with: Writer(["Ana lands at six."]), as: "Samantha")
        #expect(await recall.notes.map(\.text) == ["Ana lands at six."])
    }

    @Test func whatHappensDuringASummaryWaitsForTheNext() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json"))
        await conversation(recall, on: 2)
        let writer = Writer(["Ana lands at six."])
        async let settled = recall.settle(with: writer, as: "Samantha")
        while await writer.asked.isEmpty { await Task.yield() }
        await recall.add(Moment(.you, "Also buy milk", at: day(2, 15)))
        _ = try await settled
        #expect(await recall.hasWaiting)
    }

    @Test func notesOverTheBudgetAreMergedOldestFirst() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json"))
        let long = String(repeating: "Something worth keeping. ", count: 30)
        let writer = Writer((1...4).map { "Note \($0). \(long)" } + ["Merged: the first notes."])
        for date in 1...4 {
            await conversation(recall, on: date)
            _ = try await recall.settle(with: writer, as: "Samantha")
        }
        let notes = await recall.notes
        #expect(notes.first?.text == "Merged: the first notes.")
        #expect(notes.first?.from == day(1, 14))
        #expect(notes.reduce(0) { $0 + $1.text.count } <= Recall.budget)
        #expect(notes.map { $0.text.prefix(7) } == ["Merged:", "Note 3.", "Note 4."])
        #expect(await writer.asked.last?.instructions.contains("Merge these dated notes") == true)
    }

    @Test func waitingIsCappedSoAnUnreachableAIDoesNotGrowItForever() async {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json"))
        for minute in 0..<200 { await recall.add(Moment(.you, "Request \(minute)", at: day(2, 10).addingTimeInterval(Double(minute) * 60))) }
        let transcript = Recall.transcript(await recall.waiting, as: "Samantha")
        #expect(transcript.split(separator: "\n").count == Recall.waitingLimit)
        #expect(transcript.hasSuffix("Request 199"))
    }

    @Test func forgettingOneOrAll() async throws {
        let folder = Folder(), file = folder.url.appending(path: "Memories.json")
        let recall = Recall(file: file), writer = Writer(["First.", "Second."])
        for date in 1...2 {
            await conversation(recall, on: date)
            _ = try await recall.settle(with: writer, as: "Samantha")
        }
        let first = try #require(await recall.notes.first)
        await recall.forget(first.id)
        #expect(await Recall(file: file).notes.map(\.text) == ["Second."])
        await recall.forgetAll()
        #expect(await Recall(file: file).notes.isEmpty)
    }

    @Test func aNoteIsDatedByItsDays() {
        #expect(Recall.dated(MemoryNote(from: day(2, 9), to: day(2, 18), text: "")) == day(2).formatted(date: .abbreviated, time: .omitted))
        #expect(Recall.dated(MemoryNote(from: day(2), to: day(4), text: "")).contains(" to "))
    }

    @Test func aDamagedFileStartsAfresh() async throws {
        let folder = Folder(), file = folder.url.appending(path: "Memories.json")
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true)
        try "{ not json".write(to: file, atomically: true, encoding: .utf8)
        let recall = Recall(file: file)
        #expect(await recall.notes.isEmpty)
        await recall.add(Moment(.you, "Hello", at: day(2)))
        #expect(try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))[.posixPermissions] as? Int == 0o600)
    }
}
