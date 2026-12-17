import Foundation
import Testing
import SamanthaBrain
import SamanthaCore
@testable import SamanthaSession

private let store = try! ProfileStore(builtIn: URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Profiles"))

/// Answers from a script and keeps every request.
private actor Script {
    var replies: [String]
    var asked: [TurnInput] = []
    var error: BrainError?
    init(_ replies: [String], error: BrainError? = nil) { (self.replies, self.error) = (replies, error) }
    func next(_ input: TurnInput) throws -> String {
        asked.append(input)
        if let error { throw error }
        return replies.isEmpty ? "" : replies.removeFirst()
    }
}

private struct ScriptedBrain: Brain {
    let script: Script
    var delay = Duration.zero
    func prepare(instructions: String) async throws {}
    func interrupt() async {}
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let text = try await script.next(input)
                    try await Task.sleep(for: delay)
                    continuation.yield(.text(text))
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

private actor Mouth: Voice, Ears {
    var said: [(text: String, voice: String)] = []
    var stops = 0, skips = 0, freshStarts = 0, isHeld = false, attention = Attention.asleep, finishes = 0
    func say(_ sentence: String, as voice: String) { said.append((sentence, voice)) }
    func skip() { skips += 1 }
    func stop() { stops += 1 }
    func hold(_ on: Bool) { isHeld = on }
    func attend(_ attention: Attention) { self.attention = attention }
    func finishNow() { finishes += 1 }
    func startOver() { freshStarts += 1 }
    var sentences: [String] { said.map(\.text) }
}

/// A session with everything around it made up.
private struct Stage {
    let session: Session
    let mouth = Mouth()
    let script: Script
    let log = Log()
    let hands = Hands()

    /// Answers instant commands.
    actor Hands {
        var outcome = Session.Outcome.done
        var done: [String] = []
        func will(_ outcome: Session.Outcome) { self.outcome = outcome }
        func add(_ what: String) { done.append(what) }
    }

    actor Log {
        var status: Session.Status?
        var chimes: [Session.Chime] = []
        var commands: [InstantCommand] = []
        func add(_ update: Session.Update) {
            switch update {
            case .status(let new): status = new
            case .chime(let chime): chimes.append(chime)
            }
        }
        func add(_ command: InstantCommand) { commands.append(command) }
    }

    init(_ replies: [String] = [], error: BrainError? = nil, answering: Set<String> = [], delay: Duration = .zero, waits: Session.Waits = .init(), placeDelay: Duration = .zero) {
        script = Script(replies, error: error)
        session = Session(
            profiles: store.profiles, active: store["samantha"]!, answering: answering,
            brain: ScriptedBrain(script: script, delay: delay), voice: mouth, ears: mouth, waits: waits,
            place: { try? await Task.sleep(for: placeDelay); return #"App: "Notes", window: """# }, perform: { [log, hands] command, _ in
                await log.add(command)
                return await hands.outcome
            })
        Task { [session, log] in for await update in session.updates { await log.add(update) } }
    }

    func hear(_ text: String) async {
        await session.heard(.started)
        await session.heard(.finished(text, lastSound: .now))
    }

    /// Waits for something that happens in the background.
    func until(_ what: Comment, _ check: () async -> Bool) async {
        for _ in 0..<400 {
            if await check() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("Never happened: \(what)")
    }

    func state(_ state: Session.State) async { await until("\(state)") { await log.status?.state == state } }

    /// Her voice says everything it was given.
    func speakAll(_ count: Int) async {
        await until("\(count) sentences") { await mouth.said.count >= count }
        for sentence in await mouth.sentences.suffix(count) { await session.voice(.began(sentence)) }
        await session.voice(.finished(count: await mouth.said.count))
    }
}

@Suite struct SessionTests {
    @Test func waitsWhenTheUserGoesOnWhileSheThinks() async {
        let stage = Stage([#"say "Of what?""#, #"say "Canberra.""#], delay: .milliseconds(20))
        await stage.session.listen()
        await stage.hear("What's the capital.")
        await stage.session.heard(.started)
        #expect(await stage.mouth.isHeld)
        await stage.until("her answer is ready") { await stage.mouth.said.count == 1 }
        // Her voice has the sentence, but is paused before the first sound.
        await stage.session.voice(.began("Of what?"))
        #expect(await stage.log.status?.state == .thinking)
        await stage.session.heard(.finished("Of Australia?", lastSound: .now))
        await stage.until("the whole question") { await stage.script.asked.count == 2 }
        #expect(await stage.script.asked[1].text.contains("What's the capital. Of Australia?"))
        #expect(await stage.script.asked[1].history.isEmpty)
        await stage.until("the second answer") { await stage.mouth.said.count == 2 }
        await stage.session.voice(.began("Canberra."))
        await stage.state(.speaking)
    }

    @Test func aNoiseWhileSheThinksOnlyDelaysHer() async {
        let stage = Stage([#"say "Canberra.""#])
        await stage.session.listen()
        await stage.hear("What's the capital of Australia?")
        await stage.session.heard(.started)
        await stage.until("her answer is ready") { await stage.mouth.said.count == 1 }
        await stage.session.voice(.began("Canberra."))
        await stage.session.heard(.nothing)
        await stage.state(.speaking)
        #expect(await !stage.mouth.isHeld)
        #expect(await stage.log.status?.saying == "Canberra.")
    }

    @Test func aSentenceOnItsWayKeepsTheReplyGoing() async {
        let stage = Stage([#"say "One. Two.""#])
        await stage.session.listen()
        await stage.hear("Count to two.")
        await stage.until("both sentences") { await stage.mouth.said.count == 2 }
        await stage.session.voice(.began("One."))
        // Sent before the second sentence arrived, handled after.
        await stage.session.voice(.finished(count: 1))
        await stage.state(.speaking)
        await stage.session.voice(.began("Two."))
        await stage.session.voice(.finished(count: 2))
        await stage.state(.listening)
    }

    @Test func speakingJustAsSheEndsDoesNotPauseTheNextAnswer() async {
        let stage = Stage([#"say "One.""#])
        await stage.session.listen()
        await stage.hear("Count to one.")
        await stage.until("the sentence") { await stage.mouth.said.count == 1 }
        await stage.session.voice(.began("One."))
        await stage.session.heard(.started)
        await stage.session.voice(.finished(count: 1))
        #expect(await !stage.mouth.isHeld)
    }

    @Test func stoppingWhileAQuestionIsPreparedDropsIt() async {
        let stage = Stage([#"say "Canberra.""#], placeDelay: .milliseconds(60))
        await stage.session.listen()
        let asking = Task { await stage.hear("What's the capital of Australia?") }
        await stage.state(.thinking)
        await stage.session.sleep()
        await asking.value
        #expect(await stage.script.asked.isEmpty)
        #expect(await stage.log.status?.state == .asleep)
    }

    @Test func theShortcutForgetsWhatWasSaidBefore() async {
        let stage = Stage()
        await stage.session.listen()
        #expect(await stage.mouth.freshStarts == 1)
        await stage.session.listen()
        #expect(await stage.mouth.freshStarts == 1)
    }

    @Test func typedControlsWorkWhileSheSpeaks() async {
        let stage = Stage([#"say "One. Two.""#])
        await stage.session.listen()
        await stage.hear("Count to two.")
        await stage.until("both sentences") { await stage.mouth.said.count == 2 }
        await stage.session.voice(.began("One."))
        await stage.session.typed("skip")
        #expect(await stage.mouth.skips == 1)
        await stage.state(.speaking)
    }

    @Test func aShortAnswerToHerQuestionIsNoEcho() async {
        let stage = Stage([#"say "The red one or the blue one?""#, #"say "Good choice.""#])
        await stage.session.listen()
        await stage.hear("Which one should I take?")
        await stage.until("her question") { await stage.mouth.said.count == 1 }
        await stage.session.voice(.began("The red one or the blue one?"))
        await stage.hear("The blue one.")
        await stage.until("the answer sent") { await stage.script.asked.count == 2 }
    }

    @Test func lockingTheScreenWhileAsleepIsSilent() async {
        let stage = Stage()
        await stage.session.sleep()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(await stage.log.chimes.isEmpty)
    }

    @Test func withTheMicrophoneOffSheAnswersAndGoesBackToSleep() async {
        let stage = Stage([#"say "Canberra.""#])
        await stage.session.setMuted(true)
        await stage.session.typed("What's the capital of Australia?")
        await stage.speakAll(1)
        await stage.state(.asleep)
        #expect(await stage.mouth.sentences == ["Canberra."])
        #expect(await stage.log.chimes.isEmpty)
    }

    @Test func wakesAndAnswersInOneBreath() async {
        let stage = Stage([#"say "Canberra. People often guess Sydney.""#])
        await stage.hear("What's the capital of Australia?")
        #expect(await stage.mouth.attention == .asleep)
        await stage.hear("Hey Samantha, what's the capital of Australia?")
        await stage.speakAll(2)
        await stage.state(.listening)
        #expect(await stage.mouth.sentences == ["Canberra.", "People often guess Sydney."])
        let asked = await stage.script.asked
        #expect(asked.count == 1)
        #expect(asked[0].text.hasSuffix("\"what's the capital of Australia?\""))
    }

    @Test func wakesWhileTheSentenceIsStillArriving() async {
        let stage = Stage()
        var live = LiveText()
        live.add("Hey Samantha, scroll")
        await stage.session.heard(.started)
        await stage.session.heard(.partial(live))
        await stage.until("the request without her name") { await stage.log.status?.heard.text == "scroll" }
        #expect(await stage.mouth.attention == .awake)
        await stage.session.heard(.finished("Hey Samantha, scroll down.", lastSound: .now))
        #expect(await stage.log.commands == [.scroll(.down, .normal)])
    }

    @Test func goesBackToSleepWhenItWasSomethingElse() async {
        let stage = Stage()
        var live = LiveText()
        live.add("Hey Samantha")
        await stage.session.heard(.partial(live))
        #expect(await stage.mouth.attention == .awake)
        await stage.session.heard(.finished("Hey Samantha's brother called", lastSound: .now))
        #expect(await stage.mouth.attention == .asleep)
        #expect(await stage.script.asked.isEmpty)
    }

    @Test func wakePhraseAloneChimes() async {
        let stage = Stage()
        await stage.hear("Hey Samantha.")
        await stage.until("a chime") { await stage.log.chimes == [.awake] }
        #expect(await stage.script.asked.isEmpty)
    }

    @Test func remembersAcrossProfiles() async {
        let stage = Stage([#"say "Rome.""#, #"say "Rome, sir.""#])
        await stage.hear("Hey Samantha, where shall I go?")
        await stage.speakAll(1)
        await stage.state(.listening)
        await stage.hear("Switch to Jarvis.")
        await stage.until("a greeting") { await stage.mouth.sentences.last == "Jarvis here, Sir." }
        #expect(await stage.mouth.said.last?.voice == "bm_lewis")
        await stage.speakAll(1)
        await stage.state(.listening)
        await stage.hear("What did you suggest?")
        await stage.until("the second question") { await stage.script.asked.count == 2 }
        let second = await stage.script.asked[1]
        #expect(second.history.map(\.role) == [.user, .assistant])
        #expect(second.history[1].text == #"say "Rome.""#)
        #expect(second.instructions.contains("Your name is Jarvis"))
    }

    @Test func onlyChosenProfilesAnswer() async {
        let one = Stage()
        await one.hear("Hey Jarvis.")
        #expect(await one.mouth.attention == .asleep)
        let all = Stage(answering: ["jarvis", "alfred"])
        await all.hear("Hey Jarvis.")
        await all.until("Jarvis") { await all.log.status?.profile.id == "jarvis" }
        #expect(await all.mouth.attention == .awake)
    }

    @Test func talkingOverHerReplacesTheAnswer() async {
        let stage = Stage([#"say "It is a long story. It began in Rome.""#, #"say "Blue.""#])
        await stage.hear("Hey Samantha, tell me a story.")
        await stage.until("two sentences") { await stage.mouth.said.count == 2 }
        await stage.session.voice(.began("It is a long story."))
        await stage.session.heard(.started)
        #expect(await stage.mouth.isHeld)
        await stage.session.heard(.finished("Actually, what's your favourite colour?", lastSound: .now))
        #expect(await stage.mouth.stops == 1)
        await stage.until("the new question") { await stage.script.asked.count == 2 }
        // Only the sentence that was heard counts as said.
        #expect(await stage.script.asked[1].history.last?.text == #"say "It is a long story.""#)
    }

    @Test func herOwnEchoAndSmallSoundsDoNotStopHer() async {
        let stage = Stage([#"say "It is a long story about a small town.""#])
        await stage.hear("Hey Samantha, tell me a story.")
        await stage.until("a sentence") { await stage.mouth.said.count == 1 }
        await stage.session.voice(.began("It is a long story about a small town."))
        for sound in ["a long story about a", "Mm-hmm.", "Yeah."] {
            await stage.hear(sound)
            #expect(await !stage.mouth.isHeld, "\(sound)")
        }
        await stage.session.heard(.started)
        await stage.session.heard(.nothing)
        #expect(await !stage.mouth.isHeld)
        #expect(await stage.mouth.stops == 0)
        await stage.hear("Stop.")
        #expect(await stage.mouth.stops == 1)
        await stage.state(.listening)
    }

    @Test func aQuestionCutInTwoIsJoined() async {
        let stage = Stage([#"say "Of what?""#, #"say "Canberra.""#], delay: .milliseconds(200))
        await stage.hear("Hey Samantha, what's the capital")
        await stage.state(.thinking)
        await stage.hear("of Australia?")
        await stage.until("both requests") { await stage.script.asked.count == 2 }
        #expect(await stage.script.asked[1].text.hasSuffix("\"what's the capital of Australia?\""))
        #expect(await stage.script.asked[1].history.isEmpty)
    }

    @Test func sleepsByPhraseAndByItself() async {
        let stage = Stage()
        await stage.hear("Hey Samantha.")
        await stage.hear("Samantha, sleep.")
        await stage.state(.asleep)
        await stage.until("both chimes") { await stage.log.chimes == [.awake, .asleep] }
        let quick = Stage(waits: .init(awake: .milliseconds(30)))
        await quick.hear("Hey Samantha.")
        await quick.until("a timeout") { await quick.log.chimes == [.awake, .timedOut] }
        #expect(await quick.mouth.attention == .asleep)
    }

    @Test func forgetsAfterALongSleep() async {
        let stage = Stage([#"say "Rome.""#, #"say "Hm?""#], waits: .init(memory: .milliseconds(20)))
        await stage.hear("Hey Samantha, where shall I go?")
        await stage.speakAll(1)
        await stage.state(.listening)
        await stage.session.sleep()
        try? await Task.sleep(for: .milliseconds(80))
        await stage.hear("Hey Samantha, what did you say?")
        await stage.until("the second question") { await stage.script.asked.count == 2 }
        #expect(await stage.script.asked[1].history.isEmpty)
    }

    @Test func problemsAreShown() async {
        for (error, words) in [(BrainError.offline, "No internet"), (.signedOut, "No AI is connected"), (.limitReached(retryAfter: 600), "10 min")] {
            let stage = Stage(error: error)
            await stage.session.typed("What's new?")
            await stage.until("\(words)") { await stage.log.status?.notice?.contains(words) == true }
            await stage.state(.listening)
        }
        let eager = Stage(["press #3"])
        await eager.session.typed("Buy it")
        await eager.until("a refusal") { await eager.log.status?.notice == "I can't control apps yet." }
        await eager.state(.listening)
    }

    @Test func memoryKeepsTenExchanges() {
        var memory = Memory()
        for i in 1...12 { memory.add(asked: "q\(i)", answered: "a\(i)") }
        #expect(memory.messages.count == 20)
        #expect(memory.messages.first?.text == "q3")
    }

    // MARK: - Asking before something risky

    private func asking(_ needsHand: Bool, answer: Duration = .seconds(20)) async -> Stage {
        let stage = Stage(waits: .init(answer: answer))
        let hands = stage.hands
        await hands.will(.question(Question("Really?", yes: "Yes", no: "No", needsHand: needsHand)) {
            await hands.add("did it")
            return .done
        })
        await stage.session.listen()
        await stage.hear("Click send.")
        await stage.state(.needsYou)
        #expect(await stage.log.status?.question?.text == "Really?")
        #expect(await stage.log.chimes.contains(.question))
        return stage
    }

    @Test func aSpokenYesIsEnoughForMostThings() async {
        let stage = await asking(false)
        await stage.hear("Yes, please.")
        await stage.state(.listening)
        #expect(await stage.hands.done == ["did it"])
        #expect(await stage.log.status?.question == nil)
    }

    @Test func theWorstNeedsAHand() async {
        let stage = await asking(true)
        for text in ["Yes.", "Samantha, yes.", "Do it."] { await stage.hear(text) }
        #expect(await stage.hands.done.isEmpty)
        #expect(await stage.log.status?.state == .needsYou)
        await stage.session.answer(true)
        #expect(await stage.hands.done == ["did it"])
        // A second click does nothing.
        await stage.session.answer(true)
        #expect(await stage.hands.done.count == 1)
    }

    @Test func everythingElseMeansNo() async {
        for text in ["No.", "Stop.", "Don't send it.", "Never mind."] {
            let stage = await asking(false)
            await stage.hear(text)
            await stage.state(.listening)
            #expect(await stage.hands.done.isEmpty, "\(text)")
            await stage.session.answer(true)
            #expect(await stage.hands.done.isEmpty, "\(text)")
        }
    }

    @Test func noAnswerMeansNo() async {
        let stage = await asking(false, answer: .milliseconds(30))
        await stage.state(.listening)
        #expect(await stage.hands.done.isEmpty)
    }

    @Test func stoppingAndSleepingDropTheQuestion() async {
        for end in [{ await $0.stop() }, { await $0.sleep() }] as [@Sendable (Session) async -> Void] {
            let stage = await asking(false)
            await end(stage.session)
            await stage.until("no question") { await stage.log.status?.question == nil }
            await stage.session.answer(true)
            #expect(await stage.hands.done.isEmpty)
        }
    }

    @Test func aNewRequestReplacesTheQuestion() async {
        let stage = await asking(false)
        await stage.hands.will(.done)
        await stage.hear("Scroll down.")
        await stage.state(.listening)
        #expect(await stage.log.commands.last == .scroll(.down, .normal))
        #expect(await stage.hands.done.isEmpty)
    }

    @Test func stoppingCutsOffWhatSheIsDoing() async {
        let stage = Stage()
        let hands = stage.hands
        await hands.will(.question(Question("Really?", yes: "Yes", no: "No")) {
            do { try await Task.sleep(for: .seconds(5)) } catch { await hands.add("stopped") }
            return .problem("too late")
        })
        await stage.session.listen()
        await stage.hear("Click send.")
        let answering = Task { await stage.session.answer(true) }
        await stage.until("it goes on") { await stage.log.status?.question == nil }
        try? await Task.sleep(for: .milliseconds(20))
        await stage.session.stop()
        await answering.value
        #expect(await stage.hands.done == ["stopped"])
        #expect(await stage.log.status?.notice == nil)
    }
}
