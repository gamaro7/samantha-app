import Foundation
import SamanthaBrain
import SamanthaCore

/// One conversation: what she heard, what she does about it, and what she says.
public actor Session {
    public enum State: Equatable, Sendable { case asleep, listening, thinking, speaking, needsYou }

    /// Everything the screen shows.
    public struct Status: Equatable, Sendable {
        public var state = State.asleep
        public var profile: Profile
        /// What is being said to her, without the wake phrase.
        public var heard = LiveText()
        /// The sentence she is saying.
        public var saying = ""
        /// Something that needs attention. It stays until the next request or until it is dismissed.
        public var notice: String?
        public var isMuted = false
        /// What she needs a yes for, while `state` is `needsYou`.
        public var question: Question?

        public init(profile: Profile) { self.profile = profile }
    }

    public enum Chime: Sendable { case awake, asleep, skipped, stopped, timedOut, question }
    public typealias Outcome = ActionOutcome

    public enum Update: Equatable, Sendable {
        case status(Status)
        case chime(Chime)
    }

    public struct Waits: Sendable {
        /// How long she stays awake without hearing anything.
        public var awake = Duration.seconds(60)
        /// How long she remembers the conversation once asleep.
        public var memory = Duration.seconds(30 * 60)
        /// How long a question waits. After that the answer is no.
        public var answer = Duration.seconds(20)
        public init(awake: Duration = .seconds(60), memory: Duration = .seconds(30 * 60), answer: Duration = .seconds(20)) {
            (self.awake, self.memory, self.answer) = (awake, memory, answer)
        }
    }

    public nonisolated let updates: AsyncStream<Update>
    private let send: AsyncStream<Update>.Continuation

    private let profiles: [Profile]
    /// Who wakes up to their own name. The profile in use always does.
    private var answering: Set<String>
    private let brain: any Brain
    private let voice: any Voice
    private let ears: any Ears
    /// The app and window in front.
    private let place: @Sendable () async -> String
    /// Carries out an instant command. Also gets the user's whole sentence, which decides what may be done without asking.
    private let perform: @Sendable (InstantCommand, String) async -> Outcome
    private let waits: Waits

    private var status: Status {
        didSet { if status != oldValue { send.yield(.status(status)) } }
    }
    private var memory = Memory()
    private var sleepTimer: Task<Void, Never>?
    private var memoryTimer: Task<Void, Never>?
    /// She woke on words that weren't final yet.
    private var isWakeCertain = true

    /// What is being done now.
    private var acting: Task<Outcome, Never>?
    private var acts = 0
    /// What happens after a yes.
    private var waiting: (go: @Sendable () async -> Outcome, timer: Task<Void, Never>)?

    /// The question being answered.
    private struct Reply {
        let id: Int
        let question: String
        let asked: String
        var sentences: [String] = []
        var begun = 0
        var isComplete = false
    }
    private var reply: Reply?
    private var replies = 0
    private var asking: Task<Void, Never>?
    private var warmed: (instructions: String, at: ContinuousClock.Instant)?
    /// Every sentence ever given to her voice.
    private var given = 0
    /// Everything given to her voice has been said.
    private var isVoiceDone = true
    /// She waits because someone is speaking.
    private var isHeld = false
    /// A sentence that was ready while she waited.
    private var ready: String?

    public init(
        profiles: [Profile], active: Profile, answering: Set<String> = [], brain: any Brain, voice: any Voice, ears: any Ears,
        waits: Waits = Waits(), place: @escaping @Sendable () async -> String,
        perform: @escaping @Sendable (InstantCommand, String) async -> Outcome
    ) {
        (self.profiles, self.answering, self.brain, self.voice, self.ears) = (profiles, answering, brain, voice, ears)
        (self.waits, self.place, self.perform) = (waits, place, perform)
        status = Status(profile: active)
        (updates, send) = AsyncStream.makeStream()
    }

    /// True when a sentence is a whole command, so there is no need to wait for more words.
    public static func isComplete(_ text: String, profiles: [Profile]) -> Bool {
        let spoken = profiles.lazy.compactMap { WakePhrase($0).request(in: text) }.first ?? text
        if profiles.contains(where: { SpokenControl.parse(spoken, active: $0, all: profiles) != nil }) { return true }
        return InstantCommand.parse(spoken).map { !$0.isOpenEnded } ?? false
    }

    // MARK: - From the user's hands

    /// The shortcut was pressed, or she was clicked. She stops talking and listens.
    public func listen() async {
        status.notice = nil
        // The answer to her question may be what they want to say.
        guard waiting == nil else { return }
        await endReply()
        // Whatever was said before wasn't meant for her.
        if status.state == .asleep { await ears.startOver() }
        await wake()
    }

    /// The shortcut was let go after being held.
    public func finishTalking() async { await ears.finishNow() }

    public func typed(_ text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if waiting != nil { return await answered(text, byHand: true) }
        if !isBusy { await wake() }
        await take(text, isTyped: true)
    }

    public func stop() async {
        let wasBusy = reply != nil || acting != nil || waiting != nil
        dropAction()
        await endReply()
        if wasBusy { send.yield(.chime(.stopped)) }
        await rest()
    }

    public func skip() async {
        guard status.state == .speaking else { return }
        send.yield(.chime(.skipped))
        await hold(false)
        await voice.skip()
    }

    public func dismiss() { status.notice = nil }
    public func notify(_ notice: String) { status.notice = notice }

    public func setMuted(_ muted: Bool) async {
        status.isMuted = muted
        status.heard = LiveText()
        if muted, status.state == .listening { await sleep(nil) }
    }

    public func sleep() async { await sleep(.asleep) }

    public func use(_ id: String) async {
        guard let profile = profiles.first(where: { $0.id == id }), profile != status.profile else { return }
        status.profile = profile
        // The instructions changed, so the provider has to read them again.
        warmUp()
    }

    public func setAnswering(_ ids: Set<String>) { answering = ids }

    // MARK: - From her ears

    public func heard(_ event: HearingEvent) async {
        switch event {
        case .started:
            guard status.state != .asleep else { return }
            sleepTimer?.cancel()
            // Also while she thinks, or she would start talking over the rest of the question.
            if isBusy { await hold(true) }
            warmUp()
        case .partial(let live):
            if status.state == .asleep {
                guard await wakeIfCalled(live.text) else { return }
                isWakeCertain = false
                warmUp()
            }
            sleepTimer?.cancel()
            if status.state == .listening { status.heard = withoutWakePhrase(live) }
        case .finished(let text, _): await finished(text)
        case .nothing:
            status.heard = LiveText()
            if waiting != nil { return }
            if isBusy { await hold(false) } else { await rest() }
        }
    }

    private func finished(_ text: String) async {
        if status.state == .asleep {
            guard await wakeIfCalled(text) else { return }
        } else if waiting != nil {
            return await answered(caller(text)?.request ?? text, byHand: false)
        } else if !isWakeCertain, caller(text) == nil {
            // The full sentence turned out to be something else.
            isWakeCertain = true
            return await sleep(nil)
        } else if status.state != .speaking {
            await useCalledProfile(text)
        }
        isWakeCertain = true

        if let reply {
            let said = reply.sentences.prefix(reply.begun).joined(separator: " "), words = Words.normalized(text)
            // "The blue one" after "the red one or the blue one?" is an answer, not an echo.
            let mayAnswer = said.contains("?") && words.count <= 4
            if !mayAnswer, EchoCheck.isEcho(heard: text, of: said) || Self.nods.contains(words.joined(separator: " ")) {
                status.heard = LiveText()
                return await hold(false)
            }
            await useCalledProfile(text)
        }

        guard let request = caller(text)?.request ?? Optional(text), !Words.normalized(request).isEmpty else {
            // The wake phrase alone.
            if reply != nil { await endReply() }
            send.yield(.chime(.awake))
            status.heard = LiveText()
            return await rest()
        }
        await take(request)
    }

    /// Small sounds that mean "go on", not "stop".
    private static let nods: Set<String> = [
        "yeah", "yes", "yep", "ok", "okay", "mm", "mhm", "mm hmm", "mmhmm", "hmm", "hm", "uh huh", "right", "sure", "i see", "oh", "ah", "uh", "um",
    ]

    /// Handles one complete request, spoken or typed.
    private func take(_ text: String, isTyped: Bool = false) async {
        status.notice = nil
        status.heard = LiveText(final: text)
        let profile = status.profile
        switch SpokenControl.parse(text, active: profile, all: profiles) {
        case .stop: return await stop()
        case .sleep: return await sleep(.asleep)
        case .skip:
            if status.state == .speaking { return await skip() }
            return await rest()
        case .carryOn where reply != nil: return await hold(false)
        case .switchTo(let id):
            await endReply()
            await use(id)
            let name = status.profile.callsYou.first.map { ", \($0)" } ?? ""
            return await announce("\(status.profile.name) here\(name).")
        case .carryOn, nil: break
        }

        if let command = InstantCommand.parse(WakePhrase(profile).withoutName(text)) {
            await endReply()
            return await act { [perform] in await perform(command, text) }
        }
        await ask(text, isTyped: isTyped)
    }

    // MARK: - Acting

    private func act(_ what: @escaping @Sendable () async -> Outcome) async {
        dropAction()
        let id = acts, task = Task { await what() }
        acting = task
        let outcome = await task.value
        // Stopped, or something newer took its place.
        guard id == acts else { return }
        acting = nil
        switch outcome {
        case .done: break
        case .problem(let problem): status.notice = problem
        case .question(let question, let go):
            sleepTimer?.cancel()
            let timer = Task { [waits] in
                try? await Task.sleep(for: waits.answer)
                if !Task.isCancelled { await self.answer(false) }
            }
            waiting = (go, timer)
            status.question = question
            send.yield(.chime(.question))
            return await enter(.needsYou)
        }
        await rest()
    }

    /// The user's answer, by click or key press.
    public func answer(_ yes: Bool) async {
        guard let go = waiting?.go else { return }
        dropAction()
        await enter(.listening)
        if yes { await act(go) } else { await rest() }
    }

    private func answered(_ text: String, byHand: Bool) async {
        let text = WakePhrase(status.profile).withoutName(text)
        guard !Words.normalized(text).isEmpty else { return }
        switch Question.answer(text) {
        case true?: if byHand || status.question?.needsHand == false { await answer(true) }
        case false?: await answer(false)
        case nil:
            // Something else was asked for instead.
            await answer(false)
            await take(text, isTyped: byHand)
        }
    }

    private func dropAction() {
        acts += 1
        acting?.cancel()
        waiting?.timer.cancel()
        (acting, waiting) = (nil, nil)
        status.question = nil
    }

    // MARK: - Waking and sleeping

    private func caller(_ text: String) -> (profile: Profile, request: String)? {
        for profile in profiles where profile.id == status.profile.id || answering.contains(profile.id) {
            if let request = WakePhrase(profile).request(in: text) { return (profile, request) }
        }
        return nil
    }

    private func wakeIfCalled(_ text: String) async -> Bool {
        guard let caller = caller(text) else { return false }
        await use(caller.profile.id)
        await wake()
        return true
    }

    private func useCalledProfile(_ text: String) async {
        if let caller = caller(text) { await use(caller.profile.id) }
    }

    private func withoutWakePhrase(_ live: LiveText) -> LiveText {
        guard let request = caller(live.text)?.request else { return live }
        return live.dropping(LiveText(final: live.text).settled.count - LiveText(final: request).settled.count)
    }

    private func wake() async {
        memoryTimer?.cancel()
        status.heard = LiveText()
        isWakeCertain = true
        keepAwake()
        await enter(.listening)
    }

    private func sleep(_ chime: Chime?) async {
        guard status.state != .asleep else { return }
        sleepTimer?.cancel()
        dropAction()
        await endReply()
        status.heard = LiveText()
        await enter(.asleep)
        if let chime { send.yield(.chime(chime)) }
        memoryTimer?.cancel()
        memoryTimer = Task { [waits] in
            try? await Task.sleep(for: waits.memory)
            if !Task.isCancelled { self.forget() }
        }
    }

    private func forget() { memory = Memory() }

    /// Starts counting down to sleep.
    private func keepAwake() {
        sleepTimer?.cancel()
        sleepTimer = Task { [waits] in
            try? await Task.sleep(for: waits.awake)
            if !Task.isCancelled { await self.sleep(.timedOut) }
        }
    }

    /// Nothing more to do for now: back to listening, unless an answer is still on its way.
    private func rest() async {
        guard reply == nil, status.state != .asleep else { return }
        // With the microphone off there is nothing to wait for.
        if status.isMuted { return await sleep(nil) }
        keepAwake()
        await enter(.listening)
    }

    private var isBusy: Bool { status.state == .thinking || status.state == .speaking }

    private func enter(_ state: State) async {
        status.state = state
        if state != .speaking { status.saying = "" }
        await ears.attend(state == .asleep ? .asleep : state == .speaking ? .speaking : .awake)
    }

    // MARK: - Asking the AI

    /// Opens the connection while the user is still talking.
    private func warmUp() {
        let instructions = Instructions.text(for: status.profile)
        if let last = warmed, last.instructions == instructions, .now - last.at < .seconds(30) { return }
        warmed = (instructions, .now)
        Task { [brain] in try? await brain.prepare(instructions: instructions) }
    }

    private func ask(_ text: String, isTyped: Bool) async {
        var question = text
        // "What's the capital… of Australia?" A pause cut the question in two, and she hasn't begun to answer.
        if !isTyped, status.state == .thinking, let reply, reply.begun == 0 { question = reply.question + " " + text }
        await endReply()
        sleepTimer?.cancel()
        replies += 1
        let id = replies
        status.heard = LiveText(final: question)
        await enter(.thinking)
        let asked = Snapshot.turn(question, on: await place())
        guard id == replies else { return }
        reply = Reply(id: id, question: question, asked: asked)
        let input = TurnInput(instructions: Instructions.text(for: status.profile), history: memory.messages, text: asked)
        asking = Task { await self.run(input, id) }
    }

    private func run(_ input: TurnInput, _ id: Int) async {
        var reader = CommandStream()
        var wantsToAct = false
        var problem: String?
        do {
            for try await case .text(let text) in brain.turn(input) {
                guard reply?.id == id else { return }
                if await handle(reader.add(text), id) { wantsToAct = true }
            }
            guard reply?.id == id else { return }
            if await handle(reader.finish(), id) { wantsToAct = true }
        } catch {
            guard reply?.id == id else { return }
            problem = Self.describe(error as? BrainError ?? .unavailable)
        }
        guard reply?.id == id else { return }
        if problem == nil, reply?.sentences.isEmpty == true {
            problem = wantsToAct ? "I can't control apps yet." : "I didn't get an answer. Please ask again."
        }
        if let problem { status.notice = problem }
        reply?.isComplete = true
        // Her voice may have caught up already, or there was nothing to say.
        if reply?.sentences.isEmpty == true || isVoiceDone { await completeReply() }
    }

    /// Returns true when the AI asked for something she can't do yet.
    private func handle(_ events: [CommandStream.Event], _ id: Int) async -> Bool {
        var wantsToAct = false
        for event in events {
            switch event {
            case .sentence(let sentence), .action(.ask(let sentence)): await say(sentence, id)
            case .action(.done(let summary)): if reply?.sentences.isEmpty == true { await say(summary, id) }
            case .action(.say), .refused: break
            case .action: wantsToAct = true
            }
        }
        return wantsToAct
    }

    private func say(_ sentence: String, _ id: Int) async {
        guard reply?.id == id else { return }
        reply?.sentences.append(sentence)
        given += 1
        isVoiceDone = false
        await voice.say(sentence, as: status.profile.voice)
    }

    /// Something she says by herself, without an AI.
    private func announce(_ sentence: String) async {
        replies += 1
        reply = Reply(id: replies, question: "", asked: "")
        reply?.isComplete = true
        await say(sentence, replies)
    }

    static func describe(_ error: BrainError) -> String {
        switch error {
        case .offline: "No internet. Instant commands still work."
        case .signedOut: "No AI is connected, or its key stopped working."
        case .limitReached(let seconds?): "Your AI plan's limit is reached. Try again in \(max(1, Int(seconds / 60))) min."
        case .limitReached(nil): "Your AI plan's limit is reached."
        case .notEligible: "This account can't be used here."
        case .declined: "The AI declined to answer that."
        case .cutOff: "The answer was cut off."
        case .interrupted, .unavailable, .failed: "The AI isn't answering right now."
        }
    }

    // MARK: - From her voice

    public func voice(_ event: VoiceEvent) async {
        guard reply != nil else { return }
        switch event {
        case .began(let sentence):
            if isHeld, status.state != .speaking { ready = sentence } else { await begin(sentence) }
        case .finished(let count):
            // One more sentence is on its way to her.
            guard count == given else { return }
            isVoiceDone = true
            if reply?.isComplete == true { await completeReply() }
        }
    }

    private func begin(_ sentence: String) async {
        reply?.begun += 1
        status.heard = LiveText()
        if status.state != .speaking { await enter(.speaking) }
        status.saying = sentence
    }

    /// Pauses her voice, or lets it go on.
    private func hold(_ on: Bool) async {
        isHeld = on
        if !on, let sentence = ready {
            ready = nil
            await begin(sentence)
        }
        await voice.hold(on)
    }

    private func completeReply() async {
        remember()
        reply = nil
        // Someone began to speak just as she ended. The next answer must not stay paused.
        if isHeld { await hold(false) }
        await rest()
    }

    /// Drops an answer that is still being made or said.
    private func endReply() async {
        // A question that is still being prepared is dropped as well.
        replies += 1
        guard reply != nil else { return }
        asking?.cancel()
        remember()
        (reply, ready, isHeld, isVoiceDone) = (nil, nil, false, true)
        await brain.interrupt()
        await voice.stop()
    }

    /// Keeps only what the user heard, so "as I said" never refers to something unsaid.
    private func remember() {
        guard let reply, !reply.question.isEmpty, reply.begun > 0 else { return }
        let said = reply.sentences.prefix(reply.begun).joined(separator: " ")
        memory.add(asked: reply.asked, answered: "say \(Snapshot.quote(said, 4_000))")
    }
}

/// The last few exchanges. Never written to disk.
struct Memory: Sendable {
    static let exchanges = 10
    private(set) var messages: [TurnInput.Message] = []

    mutating func add(asked: String, answered: String) {
        messages += [.init(.user, asked), .init(.assistant, answered)]
        if messages.count > Self.exchanges * 2 { messages.removeFirst(messages.count - Self.exchanges * 2) }
    }
}
