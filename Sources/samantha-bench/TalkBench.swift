import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSpeech

/// Whole conversations with the app's own listener, session and voice. Recorded questions are played to her at the
/// speed of speech, and a clock stands in for the loudspeaker.
enum TalkBench {
    private static func percent(_ part: Int, _ whole: Int) -> Double { Double(part) / Double(max(whole, 1)) * 100 }

    // MARK: - How long an answer takes

    /// From the last sound of a question to the first sound of the answer.
    static func run(_ options: Options) async throws {
        let connection = options.string("connection", "fake"), delay = options.int("delay", 600)
        let brain: any Brain, name: String
        switch connection {
        case "fake": (brain, name) = (FakeBrain(delay: .milliseconds(delay)), "fake AI, \(delay) ms")
        case "claude": (brain, name) = (try Connections.claude(options), "Claude \(options.string("model", "haiku"))")
        case "chatgpt":
            let (chatGPT, model) = try await Connections.chatGPT(options)
            (brain, name) = (chatGPT, "ChatGPT \(model)")
        case "deepseek", "openai", "server": (brain, name) = try Connections.compatible(options)
        default: throw BenchError("Use --connection fake, claude, chatgpt, deepseek, openai or server")
        }
        let questions = try await Questions.load()
        let watched = WatchedBrain(brain: brain), log = watched.log
        let stage = try await Stage(brain: watched)
        await stage.session.listen()

        var total = Timings(), own = Timings(), ai = Timings(), noticed = Timings(), spoken = Timings()
        var short = 0, replies = 0, looks = 0, errors = 0, words = 0
        for run in 1...options.int("runs", 3) {
            for question in questions {
                await stage.clear()
                let turns = await log.turns.count
                let (_, lastSound) = try await stage.hear(question.samples, silence: 20) { await stage.output.firstSound != nil }
                _ = await stage.until(30) { await log.isDone }
                let firstSound = await stage.output.firstSound
                let heard = await stage.notes.heard.map(\.text).joined(separator: " ")
                await stage.session.stop()

                let expected = Words.normalized(question.text), wrong = Words.errors(expected: expected, heard: Words.normalized(heard))
                if wrong > 0 { print("  \"\(question.text)\" was heard as \"\(heard)\"") }
                errors += wrong
                words += expected.count
                replies += 1
                let events = await log.events
                looks += events.count { $0 == .action(.look) }
                if events.allSatisfy({ if case .sentence = $0 { true } else if case .action(.say) = $0 { true } else { false } }),
                    events.count(where: { if case .sentence = $0 { true } else { false } }) <= 2 { short += 1 }
                guard let firstSound, let ready = await log.firstSentence, let asked = await log.turns.dropFirst(turns).last?.asked else {
                    print("  no spoken answer to: \(question.text)")
                    continue
                }
                let wait = (firstSound - lastSound).milliseconds, thinking = (ready - asked).milliseconds
                total.add(wait)
                ai.add(thinking)
                own.add(wait - thinking)
                noticed.add((asked - lastSound).milliseconds)
                spoken.add((firstSound - ready).milliseconds)
            }
            print("  run \(run): \(total.summary)")
        }
        print("""
            \(name)
            Last sound to question sent   \(noticed.summary)
            AI, to its first sentence     \(ai.summary)
            First sentence to her voice   \(spoken.summary)
            """)
        print(String(format: "Words misheard: %.1f%% of %d", percent(errors, words), words))
        print("One or two sentences: \(short) of \(replies). Screenshots asked for: \(looks)")
        if connection != "fake" {
            let (typical, slow) = connection == "claude" ? (2_000.0, 3_000.0) : (3_000.0, 4_500.0)
            report("Reply heard, \(name), typical \(Int(typical)) and slow \(Int(slow)) ms",
                   total.typical <= typical && total.slowCase <= slow, total.summary)
        }
        report("Samantha's own share, typical 700 and slow 800 ms", own.typical <= 700 && own.slowCase <= 800, own.summary)
    }

    // MARK: - Talking over her

    private static let interruptions = [
        "Stop.", "Wait, what about Tuesday?", "No, the other one.", "Hold on a second.", "What do you mean by that?",
        "Samantha, stop.", "Can you say that more simply?", "Actually, never mind.", "Tell me about Rome instead.", "That's enough.",
        "How long will that take?", "I already know that part.", "Is that open on Sundays?", "Go back to the first one.", "Sorry, say that again.",
        "What's the weather like there?", "Please be quiet.", "And how much does it cost?", "Let's talk about something else.", "Who told you that?",
    ]

    /// From the first sound of an interruption until she is quiet.
    static func interrupt() async throws {
        let items = interruptions.enumerated().map { Recordings.Item(text: $1, voice: Recordings.voices[$0 % Recordings.voices.count]) }
        let audio = try await Recordings.load("interruptions", items)
        let question = try await Questions.load()[0]
        let long = "Let me tell you about the long road through the mountains, which takes most of the day. "
            + "It starts by the river and climbs slowly past the old mill and the orchards. Further up there is a small village with one very good bakery."
        let stage = try await Stage(brain: FakeBrain(delay: .milliseconds(100), answer: long))
        await stage.session.listen()
        var quiet = Timings(), caught = 0
        for (text, samples) in zip(interruptions, audio) {
            await stage.clear()
            try await stage.hear(question.samples, silence: 10) { await stage.output.firstSound != nil }
            try await stage.hear([], silence: 1.5)
            await stage.clear()
            let onset = Recordings.firstSound(samples)
            let (start, _) = try await stage.hear(samples, silence: 2) { await stage.output.silencedAt != nil }
            let held = await stage.output.heldAt, ended = await stage.output.silencedAt
            if let held, ended != nil {
                caught += 1
                quiet.add((held - start).milliseconds - onset * 1_000)
            } else {
                print("  not caught: \"\(text)\", heard \(await stage.notes.heard.map(\.text)), paused: \(held != nil)")
            }
            await stage.session.stop()
            try await stage.hear([], silence: 0.5)
        }
        report("At least 19 of 20 interruptions caught", caught >= 19, "\(caught) of \(audio.count)")
        report("Quiet when talked over, typical 300 and slow 500 ms", quiet.typical <= 300 && quiet.slowCase <= 500, quiet.summary)
    }

    // MARK: - Changing who she is

    /// "Switch to Jarvis", and whether he knows what was said before.
    static func switching() async throws {
        let order = ["Jarvis", "Alfred", "Samantha"]
        let items = (0..<12).map { Recordings.Item(text: "Switch to \(order[$0 % 3]).", voice: Recordings.voices[$0 % Recordings.voices.count]) }
        let audio = try await Recordings.load("switching", items)
        let questions = try await Questions.load()
        let watched = WatchedBrain(brain: FakeBrain(delay: .milliseconds(200))), log = watched.log
        let stage = try await Stage(brain: watched)
        await stage.session.listen()
        try await stage.hear(questions[0].samples, silence: 10) { await stage.output.firstSound != nil }
        await stage.session.stop()

        var changed = Timings(), greeted = Timings(), right = 0
        for (item, samples) in zip(items, audio) {
            let name = item.text.dropFirst(10).dropLast()
            let profile = stage.profiles[String(name).lowercased()]!
            await stage.clear()
            let (_, last) = try await stage.hear(samples, silence: 3) { await stage.output.firstSound != nil }
            guard let at = await stage.notes.changedProfile, let sound = await stage.output.firstSound, await stage.notes.status?.profile == profile else {
                print("  did not switch to \(name), heard \(await stage.notes.heard.map(\.text))")
                continue
            }
            changed.add((at - last).milliseconds)
            greeted.add((sound - last).milliseconds)
            await stage.session.stop()
            // The next question goes out in the new character, with the conversation so far.
            let turns = await log.turns.count
            await stage.session.typed("And why is that?")
            _ = await stage.until { await log.turns.count > turns }
            let input = await log.turns.last!.input
            if input.instructions == Instructions.text(for: profile), input.history.first?.text.contains("Australia") == true { right += 1 }
            await stage.session.stop()
        }
        report("\"Switch to …\" changes everything within 1 s of the last sound", changed.values.count == items.count && changed.worst <= 1_000, changed.summary)
        report("The new voice is heard within 1 s", greeted.values.count == items.count && greeted.worst <= 1_000, greeted.summary)
        report("The new character remembers the conversation", right == items.count, "\(right) of \(items.count)")
    }
}
