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
    @Test func aReplySavedByAnEarlierVersionStillOpens() throws {
        let line = #"{"id":"6D8E62D1-0308-46C1-A811-4F814091FC9F","at":"2026-12-21T00:53:46Z","kind":"her","by":"Jarvis","text":"On my way."}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let moment = try decoder.decode(Moment.self, from: Data(line.utf8))
        #expect(moment.kind == .reply && moment.by == "Jarvis")
    }

    @Test func whatWorkedIsKeptOnceAndWhatWasTaughtWins() async throws {
        let folder = Folder(), lessons = Lessons(file: folder.url.appending(path: "Lessons.json"))
        await lessons.learn(from: "Tell Amy on WhatsApp I'm late", steps: ["Opened WhatsApp", "Pressed Amy in WhatsApp", "Pressed Send in WhatsApp"], at: day(2))
        await lessons.learn(from: "Tell Amy on WhatsApp I'm home", steps: ["Opened WhatsApp", "Pressed Amy in WhatsApp", "Pressed Send in WhatsApp"], at: day(3))
        await lessons.learn(from: "Play some jazz", steps: ["Opened Music"], at: day(3))
        #expect(await Set(lessons.all.filter { !$0.isTaught }.map(\.when)) == ["Tell Amy on WhatsApp I'm home", "Play some jazz"], "The same steps are kept once, with the newest words")
        await lessons.teach(when: "text Amy", how: "use Messages", at: day(4))
        await lessons.teach(when: "Text Amy", how: "use WhatsApp", at: day(5))
        let fitting = await lessons.fitting("Text Amy that I'm running late")
        #expect(fitting.map(\.how) == ["use WhatsApp", "Opened WhatsApp, Pressed Amy in WhatsApp, Pressed Send in WhatsApp"])
        #expect(Lessons.written(fitting).hasPrefix(#""Text Amy": use WhatsApp (taught by the user)"#))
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
        try await history.add(Moment(.reply, "It’s midnight.", by: "Alfred", at: day(4, 0)))
        let days = await history.days()
        #expect(days.map { calendar.component(.day, from: $0.date) } == [4, 3, 2])
        #expect(days[2].moments.map(\.text) == ["Opened WhatsApp", "Open WhatsApp"])
        #expect(days[0].moments.first?.by == "Alfred")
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
        try await history.add(Moment(.you, "Tell Amy I’m late", at: day(3, 9)))
        try await history.add(Moment(.did, "Sent a message in WhatsApp", detail: "To Amy", at: day(3, 9, minute: 1)))
        try await history.add(Moment(.you, "Remind me about the café", at: day(3, 23, minute: 30)))
        try await history.add(Moment(.you, "Good morning", at: day(4, 7)))
        try await history.add(Moment(.you, "Tell Amy I’m here", at: day(5, 8)))
        let third = try #require(LocalTime.span(from: "2026-03-03", to: "2026-03-03", calendar: calendar))
        #expect(await history.moments(in: third).map(\.text) == ["Tell Amy I’m late", "Sent a message in WhatsApp", "Remind me about the café"])
        let night = try #require(LocalTime.span(from: "2026-03-03T23:00", to: "2026-03-04T07:00", calendar: calendar))
        #expect(await history.moments(in: night).map(\.text) == ["Remind me about the café", "Good morning"])
        let week = try #require(LocalTime.span(from: "2026-03-01", to: "2026-03-07", calendar: calendar))
        #expect(await history.moments(in: week, matching: "amy").map(\.text) == ["Tell Amy I’m late", "Sent a message in WhatsApp", "Tell Amy I’m here"])
        #expect(await history.moments(in: week, matching: "CAFE i'm").isEmpty)
        #expect(await history.moments(in: week, matching: "cafe remind").count == 1)
    }

    @Test func theLastTimeSheSpokeIsFoundAcrossDays() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        #expect(await history.last(.reply, before: day(9)) == nil)
        try await history.add(Moment(.reply, "Good night", at: day(3, 23)))
        try await history.add(Moment(.reply, "Good morning", at: day(5, 8)))
        try await history.add(Moment(.you, "Play some jazz", at: day(6, 9)))
        #expect(await history.last(.reply, before: day(9)) == day(5, 8))
        #expect(await history.last(.reply, before: day(5, 8)) == day(3, 23))
        #expect(await history.last(.reply, before: day(3, 9)) == nil)
    }

    @Test func troublesNameWhatWasAsked() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.you, "Tell Amy in Messages I'm here", at: day(3, 9)))
        try await history.add(Moment(.did, "Opened Messages", at: day(3, 9)))
        try await history.add(Moment(.failed, "Pressed Amy in Messages", detail: "Amy isn't in your chats", at: day(3, 9, minute: 1)))
        try await history.add(Moment(.you, "Play some jazz", at: day(3, 10)))
        try await history.add(Moment(.did, "Opened Music", at: day(3, 10)))
        let week = try #require(LocalTime.span(from: "2026-03-01", to: "2026-03-07", calendar: calendar))
        let troubles = await history.troubles(in: week)
        #expect(troubles.map(\.said) == ["Tell Amy in Messages I'm here"])
        #expect(troubles.first?.step == "Pressed Amy in Messages" && troubles.first?.problem == "Amy isn't in your chats")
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

    @Test func passwordsCodesAndCardNumbersAreNeverKept() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        let said: [(Moment.Kind, String)] = [
            (.you, "My wifi password is tulip-forty-two, type it in the box"),
            (.you, "Type hunter2 into the passcode box"),
            (.question, "Type the security code 7723 into the box?"),
            (.you, "My bank PIN is 4471"),
            (.you, "the door code is 9083"),
            (.you, "The gate code is four eight two one"),
            (.you, "My code: 5-3-1-7"),
            (.you, "the alarm code is 66 21"),
            (.reply, "What's the password for the router?"),
            (.you, "My passwords are hunter2 and swordfish"),
            (.you, "Pay with 4111 1111 1111 1111 please"),
            (.you, "my card is 4111111111111111 123"),
            (.you, "use 4111 1111 1111 1111 12 26"),
            (.did, "Pressed Change password in Settings"),
            (.you, "Pin this tab"),
            (.you, "Call +44 20 7946 0958"),
            (.you, "Find my order 112-9031023-5512"),
            (.you, "Track my order 200082229831355"),
            (.you, "Where is order 413-1860913-9099603?"),
            (.you, "Tell Claude Code to fix issue 123"),
            (.you, "Open VS Code at line 250"),
        ]
        for (hour, line) in said.enumerated() {
            try await history.add(Moment(line.0, line.1, detail: line.0 == .question ? "Yes" : nil, at: day(2, hour)))
        }
        let texts = Array(await history.days().flatMap(\.moments).map(\.text).reversed())
        let all = texts.joined(separator: " ")
        for secret in ["tulip", "hunter2", "swordfish", "7723", "4471", "9083", "four eight", "5-3-1-7", "66 21", "4111"] { #expect(!all.contains(secret)) }
        #expect(texts.filter { $0 == Secret.notKept }.count == 10)
        #expect(texts.suffix(11) == [
            "Pay with ••• please", "my card is •••", "use •••", "Pressed Change password in Settings", "Pin this tab", "Call +44 20 7946 0958",
            "Find my order 112-9031023-5512", "Track my order 200082229831355",
            "Where is order 413-1860913-9099603?", "Tell Claude Code to fix issue 123", "Open VS Code at line 250",
        ])
    }

    @Test(arguments: [
        ("What's your PIN?", Secret.Asked.secret), ("What's the password for the router?", .secret), ("Please read me the verification code.", .secret),
        ("What code did they send you?", .code), ("Tell me the code they sent you.", .code), ("Please read me the six digit code.", .code),
        ("Opening the code in Cursor.", .code), ("Which tab should I pin?", .code), ("Done, the note is saved.", nil),
        ("Should I send that to Claude Code?", nil), ("Want me to open it in VS Code?", nil),
    ])
    func herLinesThatAskForASecretAreSpotted(sentence: String, asked: Secret.Asked?) {
        #expect(Secret.asks(sentence) == asked)
    }

    @Test(arguments: [
        ("482913", Secret.Asked.code, true), ("four eight two nine one three", .code, true), ("It's 48 29 13", .code, true),
        ("Hold on, let me check my phone", .code, false), ("The third one", .code, false), ("hunter2", .secret, true), ("Hold on", .secret, true),
    ])
    func anAnswerToACodeHoldsANumber(said: String, asked: Secret.Asked, isAnswer: Bool) {
        #expect(Secret.answers(said, asked) == isAnswer)
    }

    @Test func searchFindsWhoSpoke() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.reply, "On my way.", by: "Jarvis", at: day(2)))
        try await history.add(Moment(.reply, "Hello.", by: "Samantha", at: day(2, 1)))
        #expect(await history.days(matching: "jarvis").flatMap(\.moments).map(\.text) == ["On my way."])
    }

    @Test func oldLinesAreFilteredWhenRead() async throws {
        let folder = Folder(), history = History(folder: folder.url, calendar: calendar)
        try await history.add(Moment(.you, "Open Notes", at: day(2)))
        let file = try #require(FileManager.default.contentsOfDirectory(at: folder.url, includingPropertiesForKeys: nil).first)
        let line = try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: "Open Notes", with: "My PIN is 4471")
        try line.write(to: file, atomically: true, encoding: .utf8)
        #expect(await history.days().flatMap(\.moments).map(\.text) == [Secret.notKept])
    }
}

@Suite struct RecallTests {
    private func conversation(_ recall: Recall, on date: Int) async {
        await recall.add(Moment(.you, "My sister Amy lands at six, remind me to leave at five", at: day(date, 14)))
        await recall.add(Moment(.reply, "I’ll remind you at five.", by: "Samantha", at: day(date, 14, minute: 1)))
        await recall.add(Moment(.question, "Add “Leave for Amy” to Reminders?", detail: "Yes", at: day(date, 14, minute: 1)))
        await recall.add(Moment(.did, "Typed in Reminders", at: day(date, 14, minute: 2)))
    }

    @Test func aConversationBecomesOneDatedNote() async throws {
        let folder = Folder(), file = folder.url.appending(path: "Memories.json")
        let recall = Recall(file: file), writer = Writer(["The user's sister Amy lands at six. Added a reminder to leave at five."])
        await conversation(recall, on: 2)
        #expect(await recall.hasWaiting)
        let spent = try await recall.settle(with: writer, as: "Samantha")
        #expect(spent.count == 1)
        #expect(await recall.notes.map(\.text) == ["The user's sister Amy lands at six. Added a reminder to leave at five."])
        #expect(await !recall.hasWaiting)
        let sent = try #require(await writer.asked.first)
        #expect(sent.text.contains("The user: My sister Amy lands at six"))
        #expect(sent.text.contains("Samantha: I’ll remind you at five."))
        #expect(sent.text.contains("Samantha asked: Add “Leave for Amy” to Reminders? The user: Yes"))
        #expect(sent.text.contains("Samantha did: Typed in Reminders"))
        #expect(sent.instructions.contains("Never write passwords"))
        #expect(await recall.remembered.contains("Amy lands at six"))
        #expect(await Recall(file: file).notes == recall.notes)
    }

    @Test func smallTalkLeavesNoNote() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json"))
        await recall.add(Moment(.you, "Hey, how are you?", at: day(2)))
        await recall.add(Moment(.reply, "Good, thanks!", at: day(2)))
        _ = try await recall.settle(with: Writer(["Nothing worth remembering in this one, just a greeting."]), as: "Samantha")
        #expect(await recall.notes.isEmpty)
        #expect(await !recall.hasWaiting)
        #expect(await recall.remembered.isEmpty)
    }

    @Test func whatWasMeantForSomeoneElseStaysOutOfHerNotesAndReadsAsOverheard() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json")), writer = Writer(["The user likes jazz."])
        let overheard = Moment(.overheard, "Leo, shoes on", at: day(2))
        await recall.add(overheard)
        #expect(await !recall.hasWaiting)
        await recall.add(Moment(.you, "I love jazz", at: day(2)))
        _ = try await recall.settle(with: writer, as: "Samantha")
        let sent = try #require(await writer.asked.first)
        #expect(sent.text.contains("I love jazz") && !sent.text.contains("Leo"))
        #expect(Recall.transcript([overheard], as: "Samantha").hasSuffix("Overheard, not meant for Samantha: Leo, shoes on"))
        #expect(Moment(.overheard, "My password is tulip42").text == Moment(.you, "My password is tulip42").text)
    }

    @Test func onlyANoteThatBeginsWithNothingCountsAsNothing() {
        #expect(Recall.isNothing("NOTHING"))
        #expect(Recall.isNothing("  nothing."))
        #expect(Recall.isNothing(""))
        #expect(!Recall.isNothing("The user has nothing planned for Friday."))
    }

    @Test func herOwnWordsAloneAreNotWorthAsking() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json")), writer = Writer([])
        await recall.add(Moment(.reply, "Hi, I’m Samantha.", at: day(2)))
        #expect(try await recall.settle(with: writer, as: "Samantha").isEmpty)
        #expect(await writer.asked.isEmpty)
    }

    @Test func aFailedSummaryKeepsTheConversationForLater() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json"))
        await conversation(recall, on: 2)
        await #expect(throws: BrainError.self) { try await recall.settle(with: Writer([], failure: .offline), as: "Samantha") }
        #expect(await recall.hasWaiting)
        _ = try await recall.settle(with: Writer(["Amy lands at six."]), as: "Samantha")
        #expect(await recall.notes.map(\.text) == ["Amy lands at six."])
    }

    @Test func whatHappensDuringASummaryWaitsForTheNext() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json"))
        await conversation(recall, on: 2)
        let writer = Writer(["Amy lands at six."])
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

    @Test func waitingIsCappedSoAnUnreachableAIDoesNotGrowItForever() async throws {
        let folder = Folder(), recall = Recall(file: folder.url.appending(path: "Memories.json")), writer = Writer([])
        for minute in 0..<200 { await recall.add(Moment(.you, "Request \(minute)", at: day(2, 10).addingTimeInterval(Double(minute) * 60))) }
        _ = try await recall.settle(with: writer, as: "Samantha")
        let transcript = try #require(await writer.asked.first).text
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
