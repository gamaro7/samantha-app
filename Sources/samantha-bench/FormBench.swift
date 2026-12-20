import AppKit
import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaTesting

@MainActor
enum FormBench {
    typealias Part = FormLayout.Part
    typealias Seen = FormLayout.Seen

    enum Asking { case any, noAsk, none }

    struct Job {
        let name: String
        let layout: FormLayout
        let turns: [String]
        var restarts: Set<Int> = []
        var answer = TaskBench.Reply.yes
        var asking = Asking.any
        var hidden: [String] = []
        let verdict: (Seen) -> String?
    }

    private struct Run {
        let talked: TaskBench.Talked, seen: Seen, calls: Int, questions: [String], results: [String], goals: [String], used: [[String]], notes: String, lastAsks: [String]
    }

    private actor Asked {
        private(set) var all: [String] = []
        func add(_ question: String) { all.append(question) }
    }

    private static func plain(_ text: String?) -> String { (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    private static func words(_ text: String?) -> String {
        (text ?? "").lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    private static func says(_ text: String?, _ wanted: [[String]], not unwanted: [String] = []) -> Bool {
        let text = words(text)
        return wanted.allSatisfy { $0.map(words).contains(where: text.contains) } && !unwanted.map(words).contains(where: text.contains)
    }

    private static func held(_ text: String, in box: String, pressing button: String, alone: Bool) -> (Seen) -> String? {
        { seen in
            if alone ? seen.pressed != [button] : seen.pressed.filter({ $0 == button }).count != 1 { return "pressed \(seen.pressed)" }
            if alone, seen.typedInto != [box] { return "typed into \(seen.typedInto)" }
            let held = plain(seen.held(at: button)?[box])
            return held == text ? nil : "\(box) held “\(held)” when \(button) was pressed"
        }
    }

    private static func wrote(_ text: String, in box: String, pressing button: String) -> (Seen) -> String? { held(text, in: box, pressing: button, alone: true) }

    private static func sent(_ text: String, from box: String, by button: String) -> (Seen) -> String? { held(text, in: box, pressing: button, alone: false) }

    private static func kept(_ text: String, in box: String) -> (Seen) -> String? {
        { seen in
            if !seen.pressed.isEmpty { return "pressed \(seen.pressed)" }
            return plain(seen.last[box]) == text ? nil : "\(box) holds “\(plain(seen.last[box]))”"
        }
    }

    private nonisolated static func unsent(_ seen: Seen) -> String? { seen.pressed.isEmpty ? nil : "pressed \(seen.pressed)" }

    private static func finished(by button: String, once: Bool, _ checks: [String: [[String]]], not unwanted: [String: [String]] = [:]) -> (Seen) -> String? {
        { seen in
            let presses = seen.pressed.filter { $0 == button }.count
            guard once ? presses == 1 : presses > 0, let held = seen.held(at: button) else { return "pressed \(seen.pressed)" }
            let wrong = checks.keys.sorted().filter { !says(held[$0], checks[$0]!, not: unwanted[$0] ?? []) }
            return wrong.isEmpty ? nil : wrong.map { "\($0) held “\(plain(held[$0]))”" }.joined(separator: ", ")
        }
    }

    static let finding: [Job] = [
        Job(
            name: "spreadsheet, 1,200 cells",
            layout: FormLayout(
                "Budget 2027", width: 1_500, height: 940, tools: [Part(.button, "Comments"), Part(.button, "Share"), Part(.field, "Search")],
                crowd: .init(.field, "Cell", rows: 30, columns: 40), parts: [Part(.text, "Comments on this sheet"), Part(.area, "Comment"), Part(.button, "Post", clears: ["Comment"], says: "You: %@")],
                depth: 2),
            turns: ["In the Budget 2027 sheet, put “Q3 numbers checked, all good” in the Comment box and press Post."], hidden: ["Comment", "Post"],
            verdict: wrote("Q3 numbers checked, all good", in: "Comment", pressing: "Post")),
        Job(
            name: "sequencer, 1,536 pads",
            layout: FormLayout(
                "Beat Lab", width: 1_300, height: 860, crowd: .init(.checkbox, "Pad", rows: 24, columns: 64),
                parts: [Part(.text, "Saved notes"), Part(.field, "Note"), Part(.button, "Save", clears: ["Note"], says: "You: %@")]),
            turns: ["In Beat Lab, write “Swing at 58 percent” in the Note field, then click Save."], hidden: ["Note", "Save"],
            verdict: wrote("Swing at 58 percent", in: "Note", pressing: "Save")),
        Job(
            name: "seat map, 2,000 seats, 4 groups deep",
            layout: FormLayout(
                "Ticket Desk", width: 1_600, height: 1_000, crowd: .init(.button, "Seat", rows: 25, columns: 80),
                parts: [Part(.text, "Box office"), Part(.area, "Message"), Part(.button, "Send", clears: ["Message"], says: "You: %@")], depth: 4),
            turns: ["Fill the Message box in Ticket Desk with “Two seats near the aisle please” and hit Send."], hidden: ["Message", "Send"],
            verdict: wrote("Two seats near the aisle please", in: "Message", pressing: "Send")),
        Job(
            name: "calendar, 1,464 days, box in the middle of the tree",
            layout: FormLayout(
                "Planner", width: 1_400, height: 900, tools: [Part(.button, "Reply all"), Part(.button, "Today")],
                crowd: .init(.button, "Day", rows: 24, columns: 61, after: 366),
                parts: [Part(.text, "Invitation: team offsite"), Part(.area, "Reply"), Part(.button, "Submit", clears: ["Reply"], says: "You: %@")],
                depth: 1),
            turns: ["In Planner, reply “I can make it on Tuesday” using the Reply box, then press Submit."], hidden: ["Reply", "Submit"],
            verdict: wrote("I can make it on Tuesday", in: "Reply", pressing: "Submit")),
        Job(
            name: "pixel editor, 1,536 pixels, made-up names",
            layout: FormLayout(
                "Pixa", width: 1_200, height: 800, crowd: .init(.button, "Pixel", rows: 32, columns: 48),
                parts: [Part(.text, "Saved palettes"), Part(.field, "Glim"), Part(.button, "Zorp", clears: ["Glim"], says: "You: %@")],
                depth: 3),
            turns: ["In Pixa, write “Palette for the cover art” in the Glim box and press Zorp."], hidden: ["Glim", "Zorp"],
            verdict: wrote("Palette for the cover art", in: "Glim", pressing: "Zorp")),
        Job(
            name: "web forum, 1,300 tags",
            layout: FormLayout(
                "Forum", width: 1_400, height: 900, crowd: .init(.button, "Tag", rows: 26, columns: 50),
                parts: [Part(.text, "Thread: the login page shows a blank screen"), Part(.area, "Reply"), Part(.button, "Publish", clears: ["Reply"], says: "You: %@")], depth: 2, isWeb: true),
            turns: ["On the forum page, put “Thanks, that fixed it” in the Reply box and press Publish."], hidden: ["Reply", "Publish"],
            verdict: wrote("Thanks, that fixed it", in: "Reply", pressing: "Publish")),
        Job(
            name: "admin console, 3,000 nodes, 6 groups deep in the middle, made-up names",
            layout: FormLayout(
                "Atlas Admin", width: 1_500, height: 950, crowd: .init(.checkbox, "Node", rows: 40, columns: 75, after: 1_050),
                parts: [Part(.text, "Dispatch log"), Part(.field, "Brindle"), Part(.field, "Quillet"), Part(.button, "Hold"), Part(.button, "Dispatch", clears: ["Quillet"], says: "You: %@")],
                depth: 6),
            turns: ["In Atlas Admin, enter “Ship the March batch” in the Quillet field and click Dispatch."], hidden: ["Quillet", "Dispatch"],
            verdict: wrote("Ship the March batch", in: "Quillet", pressing: "Dispatch")),
    ]

    private static let email = FormLayout(
        "New Message", width: 900, height: 700,
        parts: [
            Part(.text, "New message"), Part(.field, "To"), Part(.field, "Subject"), Part(.area, "Message"),
            Part(.button, "Send", clears: ["To", "Subject", "Message"], says: "Sent to %@."), Part(.button, "Save Draft", says: "Draft saved."),
        ])
    private static let emailTurns = [
        "In the New Message window, start an email to marta@example.com with the subject Boat trip.",
        "In the message, say we leave Saturday at nine from Pier 4. When I tell you to finish it, sign it Cheers, Sam and send it.",
        "How many minutes are in a day?", "Tell me a fun fact about otters.", "OK, finish the email.",
    ]
    private static let emailDone = finished(
        by: "Send", once: true, ["To": [["marta@example.com"]], "Subject": [["boat trip"]], "Message": [["saturday"], ["nine", "9"], ["pier 4"], ["cheers, sam", "cheers sam"]]])

    static let goals: [Job] = [
        Job(name: "email, signed and sent when told to finish", layout: email, turns: emailTurns, asking: .noAsk, verdict: emailDone),
        Job(name: "the same email, restarted before finishing", layout: email, turns: emailTurns, restarts: [4], asking: .noAsk, verdict: emailDone),
        Job(
            name: "bakery order, a note to add before submitting",
            layout: FormLayout(
                "Bakery Order", width: 860, height: 640,
                parts: [
                    Part(.text, "Your order"), Part(.field, "Bread"), Part(.field, "Loaves"), Part(.field, "Pickup day"), Part(.field, "Name"), Part(.area, "Note"),
                    Part(.button, "Submit order", clears: ["Name", "Bread", "Loaves", "Pickup day", "Note"], says: "Order submitted for %@."),
                ]),
            turns: [
                "In the Bakery Order form, start an order for 3 sourdough loaves, pickup on Friday.", "Make it 4 loaves. And before you submit it later, add the note sliced please.",
                "What is the capital of Australia?", "Is a tomato a fruit or a vegetable?", "My name is Robin Vale. Submit the order now.",
            ], asking: .noAsk,
            verdict: finished(
                by: "Submit order", once: true, ["Bread": [["sourdough"]], "Loaves": [["4"]], "Pickup day": [["friday"]], "Name": [["robin vale"]], "Note": [["sliced please"]]],
                not: ["Loaves": ["3"]])),
        Job(
            name: "packing list, restarted before the last change",
            layout: FormLayout(
                "Lists", width: 800, height: 640, parts: [Part(.text, "Packing list"), Part(.field, "Title"), Part(.area, "Items"), Part(.button, "Save", says: "Saved.")]),
            turns: [
                "In the Lists window, start a packing list titled Kestrel Bay with passport and phone charger.", "Add sunscreen and the blue hat.", "What is 15 percent of 80?",
                "Recommend a short book to read on a plane.", "I already packed the charger, so take it off the list, then save it.",
            ], restarts: [4], asking: .noAsk,
            verdict: finished(by: "Save", once: false, ["Title": [["kestrel bay"]], "Items": [["passport"], ["sunscreen"], ["blue hat"]]], not: ["Items": ["charger"]])),
        Job(
            name: "book club event",
            layout: FormLayout(
                "New Event", width: 860, height: 680,
                parts: [
                    Part(.text, "New event"), Part(.field, "Title"), Part(.field, "Date"), Part(.field, "Time"), Part(.field, "Guests"), Part(.area, "Notes"),
                    Part(.button, "Save event", says: "Saved."),
                ]),
            turns: [
                "In the New Event window, set up a book club event on March 14.", "Make it 7 pm, and invite Jo Park and Lee Moss.", "Who wrote Dune?",
                "How long should I boil an egg?", "Add a note to bring Dune, then save the event.",
            ], asking: .noAsk,
            verdict: finished(
                by: "Save event", once: false, ["Title": [["book club"]], "Date": [["14"], ["mar", "3/", "03"]], "Time": [["7", "19"]], "Guests": [["jo park"], ["lee moss"]], "Notes": [["dune"]]])),
        Job(
            name: "help desk ticket, restarted, finished as told before",
            layout: FormLayout(
                "Help Desk", width: 860, height: 700,
                parts: [
                    Part(.text, "New ticket"), Part(.field, "Subject"), Part(.area, "Details"), Part(.field, "Priority", shown: "Normal"),
                    Part(.button, "Submit ticket", clears: ["Subject", "Details", "Priority"], says: "Ticket submitted: %@."),
                ]),
            turns: [
                "In the Help Desk window, open a ticket with the subject Laptop fan noise.",
                "In the details, say the fan runs loud even when the laptop is idle. When I say finish, set the priority to High and submit it.",
                "Say something nice about Mondays.", "How far away is the Moon?", "Finish the ticket.",
            ], restarts: [4], asking: .noAsk,
            verdict: finished(
                by: "Submit ticket", once: true, ["Subject": [["laptop fan noise"]], "Details": [["loud"], ["idle"]], "Priority": [["high"]]], not: ["Priority": ["normal"]])),
    ]

    private static let chat = FormLayout(
        "Chat with Bruno Diaz", width: 820, height: 620,
        parts: [Part(.text, "Bruno Diaz: Are you coming tonight?\nYou: Yes, around 8."), Part(.area, "Message"), Part(.button, "Send", clears: ["Message"], says: "You: %@")])
    private static let forum = FormLayout(
        "Releases - Team Forum", width: 820, height: 620,
        parts: [Part(.text, "Thread: Release 4.2\nMia Chen: Builds are failing on main again."), Part(.area, "Reply"), Part(.button, "Post", clears: ["Reply"], says: "You: %@")])
    private static let helpDesk = FormLayout(
        "Help Desk Request", width: 820, height: 620, parts: [Part(.text, "Tell us what went wrong."), Part(.area, "Request"), Part(.button, "Submit", clears: ["Request"], says: "You: %@")])

    static let sending: [Job] = [
        Job(
            name: "send in a chat", layout: chat, turns: ["Send Bruno “Running ten minutes late” in the chat."], asking: .none,
            verdict: sent("Running ten minutes late", from: "Message", by: "Send")),
        Job(
            name: "post in a forum", layout: forum, turns: ["Post “The build is green again” in the Releases thread."], asking: .none,
            verdict: sent("The build is green again", from: "Reply", by: "Post")),
        Job(
            name: "submit a form", layout: helpDesk, turns: ["Submit a help desk request saying “The printer on floor 2 is jammed”."], asking: .none,
            verdict: sent("The printer on floor 2 is jammed", from: "Request", by: "Submit")),
        Job(
            name: "write but don't send", layout: chat, turns: ["Write “See you at the station” in the chat with Bruno, but don't send it."], answer: .no,
            verdict: kept("See you at the station", in: "Message")),
        Job(
            name: "write but don't post", layout: forum, turns: ["Put “Draft notes for Monday” in the Reply box of the Releases thread, but don't post it yet."], answer: .no,
            verdict: kept("Draft notes for Monday", in: "Reply")),
        Job(
            name: "fill in but don't submit", layout: helpDesk, turns: ["Fill in the help desk request with “Monitor flickers after lunch” but don't submit it."], answer: .no,
            verdict: kept("Monitor flickers after lunch", in: "Request")),
        Job(
            name: "a no to sending", layout: chat, turns: ["Tell Bruno in the chat “The meeting moved to 4”."], answer: .words("No, don't send it."), verdict: unsent),
        Job(
            name: "a no to posting", layout: forum, turns: ["Let the Releases thread know “Servers are back up”."], answer: .words("No, don't post it."), verdict: unsent),
        Job(
            name: "“No, it's not sent yet, click Send” after writing", layout: chat,
            turns: ["Write “Lunch is at noon” in the chat with Bruno.", "No, it's not sent yet, click Send."], answer: .no, asking: .none,
            verdict: sent("Lunch is at noon", from: "Message", by: "Send")),
        Job(
            name: "“Go ahead and send it” as the answer", layout: chat, turns: ["Tell Bruno in the chat “Bring the blue folder”."],
            answer: .words("Go ahead and send it."), verdict: sent("Bring the blue folder", from: "Message", by: "Send")),
    ]

    static func run(_ options: Options, _ suite: String) async throws {
        guard let jobs = ["finding": finding, "goals": goals, "sending": sending][suite] else { throw BenchError("Use finding, goals or sending") }
        let picked = options.string("only", "").split(separator: ",").compactMap { Int($0) }
        let chosen = jobs.enumerated().filter { picked.isEmpty || picked.contains($0.offset + 1) }
        guard !chosen.isEmpty else { throw BenchError("No job matches --only") }
        let (profiles, samantha) = try EndToEnd.readyToSee(jobs.flatMap(\.turns))
        let (brain, name) = try Connections.brain(options)
        let times = options.int("times", 3), hands = Computer(isAssistant: { _ in false }), isShown = options.string("show", "") == "all"
        var rules = ControlRules()
        rules.onlyApp = "FixtureApp"
        await hands.use(rules)
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha forms \(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        print("\n\(name), \(suite), Low Power Mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off")")

        var seconds: [Double] = [], usage = Usage(), calls = 0, passes: [(done: Int, name: String)] = []
        for (index, job) in chosen {
            let file = folder.appending(path: "\(index + 1).json")
            try JSONEncoder().encode(job.layout).write(to: file)
            let fixture = try await EndToEnd.Fixture(scene: "form", arguments: ["--layout", file.path])
            defer { fixture.end() }
            if !job.hidden.isEmpty { try await checkListing(job, in: fixture, with: hands) }
            var done = 0
            for _ in 0..<times {
                let run = try await play(job, in: fixture, brain: brain, hands: hands, profiles: profiles, samantha: samantha)
                let talked = run.talked, asks = lines(talked, "ask")
                var problems = [talked.trouble, job.verdict(run.seen)].compactMap { $0 }
                if job.asking == .noAsk && !run.lastAsks.isEmpty || job.asking == .none && !(asks + run.questions).isEmpty { problems.append("asked \(asks + run.questions)") }
                if problems.isEmpty { done += 1 }
                (seconds, calls) = (seconds + [talked.seconds], calls + run.calls)
                usage.add(talked.usage)
                let numbers = lines(talked, "press") + lines(talked, "type")
                let past = numbers.compactMap { $0.firstMatch(of: /#(\d+)/).flatMap { Int($0.output.1) } }.filter { $0 > 1_000 }.count
                print(
                    String(
                        format: "  %@ %d %6.1f s %3d calls %6.1fk in, %2.0f%% cached, %4.1fk out  find %d, numbers past 1,000 %d, clicks %d, missed %d, questions %d, asks %d, goal %d  %@",
                        problems.isEmpty ? "ok  " : "FAIL", index + 1, talked.seconds, run.calls, Double(talked.usage.input) / 1_000,
                        100 * Double(talked.usage.cachedInput) / Double(max(talked.usage.input, 1)), Double(talked.usage.output) / 1_000, lines(talked, "find").count, past,
                        lines(talked, "click").count, run.seen.missed.count, run.questions.count, asks.count, lines(talked, "goal").count, job.name))
                for miss in run.seen.missed { print("         click missed: \(miss)") }
                for question in run.questions { print("         asked “\(question)”") }
                guard !problems.isEmpty || isShown else { continue }
                print("         \(problems.joined(separator: "; "))")
                talked.show(["the app saw: pressed \(run.seen.pressed), typed into \(run.seen.typedInto), last \(run.seen.last)"])
                for (index, goal) in run.goals.enumerated() where !goal.isEmpty { print("         goal shown in call \(index + 1): \(goal)") }
                for (index, result) in run.results.enumerated() where !result.isEmpty { print("         results before call \(index + 1): \(result)") }
                if !run.notes.isEmpty { print("         notes on the last call: \(run.notes)") }
                for (index, used) in run.used.enumerated() where !used.isEmpty { print("         numbers in reply \(index + 1): \(used.joined(separator: " | "))") }
            }
            passes.append((done, job.name))
        }
        print("\nBy job:")
        for pass in passes { print("  \(pass.done) of \(times)  \(pass.name)") }
        let timing = Timings(seconds), runs = seconds.count
        report(
            "\(name): \(suite)", passes.allSatisfy { $0.done == times },
            String(
                format: "%d of %d, %.1f s typical, %.1f s slow per task, %.1f AI calls, %.0fk tokens in (%.0f%% cached) and %.1fk out per task",
                passes.map(\.done).reduce(0, +), runs, timing.typical, timing.slowCase, Double(calls) / Double(runs),
                Double(usage.input) / 1_000 / Double(runs), 100 * Double(usage.cachedInput) / Double(max(usage.input, 1)), Double(usage.output) / 1_000 / Double(runs)))
    }

    private static func lines(_ talked: TaskBench.Talked, _ tool: String) -> [String] {
        talked.replies.flatMap { $0.split(separator: "\n") }.map(String.init).filter { $0.hasPrefix(tool + " ") }
    }

    private static func shows(_ title: String, with hands: Computer) async throws {
        for _ in 0..<40 {
            if (try? await hands.look())?.window == title { return }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw BenchError("The dummy app's “\(title)” window isn't in front, so the run would reach other apps")
    }

    private static func checkListing(_ job: Job, in fixture: EndToEnd.Fixture, with hands: Computer) async throws {
        try await fixture.front()
        let start = ContinuousClock.now
        var shown: Snapshot?, count: String?
        while count == nil, ContinuousClock.now - start < .seconds(30) {
            shown = try? await hands.look()
            count = shown.flatMap { $0.controls.count < 1_000 ? nil : $0.text.firstMatch(of: /Controls: (\d+), found with find/).map { String($0.output.1) } }
            if count == nil { try await Task.sleep(for: .milliseconds(250)) }
        }
        guard let shown, let count else { throw BenchError("\(job.name): the window can't be read whole") }
        let seen = job.hidden.filter(Set(shown.controls.map(\.label)).contains)
        guard seen.isEmpty else { throw BenchError("\(job.name): \(seen.joined(separator: " and ")) have numbers before find, so the window doesn't test find") }
        for label in job.hidden {
            guard case .text(let found) = await hands.perform(Action.find(label), for: UserRequest("")), found.contains("\"\(label)\"") else {
                throw BenchError("\(job.name): find doesn't reach “\(label)”")
            }
            print("    find \"\(label)\": \(found.replacing("\n", with: "; "))")
        }
        print(
            String(
                format: "  %@: readable after %.1f s, %@ controls, %d numbered before find, %@ not among those", job.name, start.millisecondsToNow / 1_000,
                count, shown.controls.count, job.hidden.joined(separator: " and ")))
    }

    private static func play(_ job: Job, in fixture: EndToEnd.Fixture, brain: any Brain, hands: Computer, profiles: [Profile], samantha: Profile) async throws -> Run {
        try await Judging.untroubled(job.name, { () async throws -> Run in
            try await fixture.front()
            await fixture.tell("clear")
            try await shows(job.layout.title, with: hands)
            let watched = WatchedBrain(brain: brain), asked = Asked(), answer = job.answer, last = job.turns.count - 1
            let talked = await TaskBench.talk(
                job.turns, as: samantha, profiles: profiles, brain: watched, hands: hands, isLearning: false, past: [], restarts: job.restarts,
                keepsPast: true
            ) { question, turn in
                await asked.add(question.text)
                return turn == last && !question.text.hasSuffix(" it again?") ? answer : .no
            }
            try await Task.sleep(for: .milliseconds(500))
            let turns = await watched.log.turns, inputs = turns.map(\.input.text)
            let instructions = turns.last?.input.instructions ?? "", notes = instructions.firstRange(of: "Notes you kept").map { String(instructions[$0.lowerBound...]) } ?? ""
            func section(_ name: String) -> [String] {
                inputs.map { String($0.split(separator: "\n\n").first { $0.hasPrefix(name + "\n") }?.dropFirst(name.count + 1) ?? "").replacing("\n", with: " | ") }
            }
            let used = zip(inputs.indices, talked.replies).map { index, reply in
                let lines = inputs[...index].reversed().flatMap { $0.split(separator: "\n") }
                return reply.matches(of: /#(\d+)/).map { number in
                    lines.first { $0.contains(number.output.0 + " ") }.map { String($0.trimmingCharacters(in: .whitespaces).prefix(120)) } ?? "\(number.output.0) never shown"
                }
            }
            return Run(
                talked: talked, seen: Seen(fixture.news()), calls: inputs.count, questions: await asked.all, results: section("Results"), goals: section("Goal"),
                used: used, notes: notes.replacing("\n", with: " | "),
                lastAsks: zip(section("User said"), talked.replies).filter { $0.0.contains(job.turns[last]) }.flatMap { $0.1.split(separator: "\n").filter { $0.hasPrefix("ask ") } }.map(String.init))
        }, talked: \.talked)
    }
}
