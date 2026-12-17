import Foundation
import SamanthaBrain
import SamanthaCore

/// One conversation: what she heard, what she does about it, and what she says.
public actor Session {
    public enum State: Equatable, Sendable { case asleep, listening, thinking, acting, speaking, needsYou, paused }

    /// Something that went wrong, and what the button beside it does about it.
    public struct Notice: Equatable, Sendable, ExpressibleByStringLiteral {
        public enum Remedy: Sendable { case dismiss, raiseLimit, connect, signIn, otherAI }
        public let text: String
        public let remedy: Remedy

        public init(_ text: String, _ remedy: Remedy = .dismiss) { (self.text, self.remedy) = (text, remedy) }
        public init(stringLiteral text: String) { self.init(text) }
    }

    /// Everything the screen shows.
    public struct Status: Equatable, Sendable {
        public var state = State.asleep
        public var profile: Profile
        /// What is being said to her, without the wake phrase.
        public var heard = LiveText()
        /// The sentence she is saying.
        public var saying = ""
        /// Something that needs attention. It stays until the next request or until it is dismissed.
        public var notice: Notice?
        public var isMuted = false
        /// What she needs a yes for, while `state` is `needsYou`.
        public var question: Question?
        /// How many she has asked. An answer says which one it is for.
        public var questions = 0
        /// What she is doing on the Mac, such as "Pressing Search", or why she waits while `state` is `paused`.
        public var doing = ""
        /// What she has done for this request, in the same words.
        public var steps: [String] = []
        /// From the first thing she does on the Mac to the last, also while the AI thinks in between. The user's mouse
        /// and keys pause her then.
        public var isWorking = false

        public init(profile: Profile) { self.profile = profile }
    }

    public enum Chime: Sendable { case awake, asleep, skipped, stopped, timedOut, question }
    public enum Update: Equatable, Sendable {
        case status(Status)
        case chime(Chime)
        /// What one answer of the AI cost.
        case used(Usage)
        /// One exchange, as the user heard it.
        case exchanged(asked: String, answered: String)
    }

    /// What the user can change in Settings while she runs.
    public struct Habits: Equatable, Sendable {
        /// Who wakes up to their own name. The profile in use always does.
        public var answering: Set<String> = []
        /// Without this only the shortcut, a click or typing wakes her.
        public var wakesByName = true
        /// How long she stays awake without hearing anything.
        public var awake = Duration.seconds(60)
        /// Talking over her stops her. Without this only "stop", her name or the shortcut does.
        public var mayBeInterrupted = true
        /// `run` is offered to the AI. The gate still asks each time.
        public var mayRunCommands = false
        /// The app for a message when the user names none.
        public var writesIn: String?
        public init() {}
    }

    public struct Waits: Sendable {
        /// How long she remembers the conversation once asleep.
        public var memory = Duration.seconds(30 * 60)
        /// How long a question waits. After that the answer is no.
        public var answer = Duration.seconds(20)
        /// How long the AI may take to begin. Then it is asked once more.
        public var firstWord = Duration.seconds(8)
        /// How long a question has to be there before a click on "yes" counts. The second half of a double click would
        /// otherwise answer the next one.
        public var glance = Duration.milliseconds(400)
        public init(memory: Duration = .seconds(30 * 60), answer: Duration = .seconds(20), firstWord: Duration = .seconds(8)) {
            (self.memory, self.answer, self.firstWord) = (memory, answer, firstWord)
        }
    }

    public nonisolated let updates: AsyncStream<Update>
    private let send: AsyncStream<Update>.Continuation

    private var profiles: [Profile]
    private var habits: Habits
    private let brain: any Brain
    private let voice: any Voice
    private let ears: any Ears
    private let hands: any Hands
    private let waits: Waits
    private let mayAsk: @Sendable () async -> Bool

    private var status: Status {
        didSet { if status != oldValue { send.yield(.status(status)) } }
    }
    private var memory = Memory()
    private var sleepTimer: Task<Void, Never>?
    private var memoryTimer: Task<Void, Never>?
    /// She woke on words that weren't final yet.
    private var isWakeCertain = true

    /// The instant command being carried out.
    private var acting: Task<Void, Never>?
    private var acts = 0
    /// What waits for the user's yes or no.
    private var waiting: (answer: CheckedContinuation<Bool, Never>, timer: Task<Void, Never>, since: ContinuousClock.Instant)?

    /// What the AI is doing about one request.
    private struct Work: Sendable {
        var request: UserRequest
        /// Its earlier rounds. Their screens are left out, because only the last one is true.
        var rounds: [TurnInput.Message] = []
        /// What came of its last commands.
        var results: [String] = []
        var steps: [String] = []
        var limits = WorkLimits()
        /// What another AI answered. She only tells the user about it.
        var news: [String] = []
    }
    private var work: Work?
    /// The controls the AI was shown last.
    private var shown: Snapshot?
    /// Work that waits for "continue", and why.
    private var held: (work: Work, why: String)?
    /// How long the user took to answer during this round.
    private var waited = Duration.zero

    /// The question being answered.
    private struct Reply {
        let id: Int
        let question: String
        var news: [String] = []
        /// The app and window it was asked in.
        var place = ""
        var sentences: [String] = []
        var begun = 0
        var isComplete = false
    }
    private var reply: Reply?
    private var replies = 0
    private var asking: Task<Void, Never>?
    /// Waits for the answer of an AI she wrote to.
    private var watching: Task<Void, Never>?
    /// Someone is speaking.
    private var isHearing = false
    private var warmed: (instructions: String, at: ContinuousClock.Instant)?
    /// Every sentence ever given to her voice.
    private var given = 0
    /// Everything given to her voice has been said.
    private var isVoiceDone = true
    /// When her voice last ended.
    private var quietSince: ContinuousClock.Instant?
    /// What is being heard began while she was talking, so it may be her own voice.
    private var isOverheard = false
    /// She waits because someone is speaking.
    private var isHeld = false
    /// A sentence that was ready while she waited.
    private var ready: String?

    public init(
        profiles: [Profile], active: Profile, habits: Habits = Habits(), brain: any Brain, voice: any Voice, ears: any Ears,
        hands: any Hands, waits: Waits = Waits(), mayAsk: @escaping @Sendable () async -> Bool = { true }
    ) {
        (self.profiles, self.habits, self.brain, self.voice, self.ears) = (profiles, habits, brain, voice, ears)
        (self.hands, self.waits, self.mayAsk) = (hands, waits, mayAsk)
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
        if status.state == .asleep {
            await ears.startOver()
            isHearing = false
        }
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
        let wasBusy = reply != nil || acting != nil || waiting != nil || held != nil
        watching?.cancel()
        dropAction()
        held = nil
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
    public func notify(_ notice: Notice) { status.notice = notice }

    /// The AI behind `brain` is another one now, and has to read the instructions first.
    public func changedAI() {
        warmed = nil
        if status.state != .asleep { warmUp() }
    }

    public func setMuted(_ muted: Bool) async {
        status.isMuted = muted
        status.heard = LiveText()
        if muted, status.state == .listening { await sleep(nil) }
    }

    public func sleep() async {
        watching?.cancel()
        await sleep(.asleep)
    }

    public func use(_ id: String) async {
        guard let profile = profiles.first(where: { $0.id == id }), profile != status.profile else { return }
        status.profile = profile
        // The instructions changed, so the provider has to read them again.
        warmUp()
    }

    // MARK: - From Settings

    public func use(_ habits: Habits) {
        guard habits != self.habits else { return }
        self.habits = habits
        // The countdown to sleep starts again with the new time.
        if status.state == .listening { keepAwake() }
    }

    /// After one was changed, added or deleted.
    public func setProfiles(_ new: [Profile]) {
        profiles = new
        guard let now = new.first(where: { $0.id == status.profile.id }) ?? new.first, now != status.profile else { return }
        status.profile = now
        if status.state != .asleep { warmUp() }
    }

    /// Lets the user hear a voice. It isn't part of the conversation.
    public func tryVoice(_ sentence: String, _ name: String) async {
        await endReply()
        await rest()
        given += 1
        await voice.say(sentence, as: name)
    }

    private var instructions: String { Instructions.text(for: status.profile, mayRunCommands: habits.mayRunCommands, writesIn: habits.writesIn) }

    // MARK: - From her ears

    public func heard(_ event: HearingEvent) async {
        switch event {
        case .started:
            // An echo takes a moment to come back.
            isOverheard = isTalking || quietSince.map { .now - $0 < .milliseconds(500) } ?? false
            isHearing = true
            guard status.state != .asleep else { return }
            readAhead()
            sleepTimer?.cancel()
            // Also while she thinks, or she would start talking over the rest of the question.
            if isBusy, habits.mayBeInterrupted || !isTalking { await hold(true) }
            warmUp()
        case .partial(let live):
            if status.state == .asleep {
                guard await wakeIfCalled(live.text) else { return }
                isWakeCertain = false
                warmUp()
            }
            sleepTimer?.cancel()
            if status.state == .listening { status.heard = withoutWakePhrase(live) }
        case .paused: if status.state != .asleep { readAhead() }
        case .finished(let text, _):
            isHearing = false
            await finished(text)
        case .nothing:
            isHearing = false
            status.heard = LiveText()
            if waiting != nil || acting != nil { return }
            if isBusy { await hold(false) } else { await rest() }
        }
    }

    private func readAhead() { Task { [hands] in await hands.prepare() } }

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

        if isTalking, !habits.mayBeInterrupted, caller(text) == nil, SpokenControl.parse(text, active: status.profile, all: profiles) == nil {
            status.heard = LiveText()
            return await hold(false)
        }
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
        case .sleep: return await sleep()
        case .skip:
            if status.state == .speaking { return await skip() }
            return await rest()
        case .carryOn where held != nil: return await carryOn()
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
            return await act(command, UserRequest(text))
        }
        // "Yes" to "Shall I go on?"
        if held != nil, let goesOn = Question.answer(text) {
            if goesOn { return await carryOn() }
            held = nil
            return await rest()
        }
        await ask(text, isTyped: isTyped)
    }

    // MARK: - Acting

    private enum Ending: Equatable { case done, text(String), problem(String), lost(String), declined }

    /// Returns when it is done, or once it takes longer than a moment, so that "stop" can still be heard.
    private func act(_ command: InstantCommand, _ request: UserRequest) async {
        dropAction()
        sleepTimer?.cancel()
        let id = acts
        let (moment, end) = AsyncStream.makeStream(of: Never.self)
        acting = Task {
            let ending = await self.settle(self.hands.perform(command, for: request))
            await self.acted(ending, id)
            end.finish()
        }
        Task {
            try? await Task.sleep(for: .milliseconds(250))
            await self.isStillActing(id)
            end.finish()
        }
        for await _ in moment {}
    }

    private func acted(_ ending: Ending, _ id: Int) async {
        // Stopped, or something newer took its place.
        guard id == acts else { return }
        acting = nil
        status.isWorking = false
        switch ending {
        case .problem(let problem), .lost(let problem): status.notice = Notice(problem)
        case .done, .text, .declined: break
        }
        await rest()
    }

    private func isStillActing(_ id: Int) async {
        guard id == acts, acting != nil, waiting == nil else { return }
        (status.doing, status.isWorking) = ("Working on it", true)
        await enter(.acting)
    }

    /// Asks the user when something needs a yes. Runs in the task that does the work, which `stop` cancels.
    private func settle(_ outcome: ActionOutcome) async -> Ending {
        var outcome = outcome
        while true {
            switch outcome {
            case .done: return .done
            case .text(let text): return .text(text)
            case .problem(let problem): return .problem(problem)
            case .lost(let lost): return .lost(lost)
            case .question(let question, let go):
                guard !Task.isCancelled, await isAllowed(question), !Task.isCancelled else { return .declined }
                await enter(.acting)
                outcome = await go()
            }
        }
    }

    private func isAllowed(_ question: Question) async -> Bool {
        sleepTimer?.cancel()
        let asked = ContinuousClock.now
        defer { waited += .now - asked }
        status.questions += 1
        return await withCheckedContinuation { answer in
            let timer = Task { [waits] in
                try? await Task.sleep(for: waits.answer)
                if !Task.isCancelled { self.answer(false) }
            }
            waiting = (answer, timer, asked)
            (status.question, status.saying, status.state) = (question, "", .needsYou)
            send.yield(.chime(.question))
            Task { [ears] in await ears.attend(.awake) }
        }
    }

    /// The user's answer, by click or key press, to the question with this number.
    public func answer(_ yes: Bool, to question: Int) {
        guard let waiting, question == status.questions, !yes || .now - waiting.since >= waits.glance else { return }
        answer(yes)
    }

    private func answer(_ yes: Bool) {
        guard let (answer, timer, _) = waiting else { return }
        timer.cancel()
        waiting = nil
        status.question = nil
        answer.resume(returning: yes)
    }

    /// The user began to use the mouse or the keyboard while she was working.
    public func userTookOver() async {
        guard status.isWorking, waiting == nil else { return }
        if acting != nil {
            dropAction()
            status.notice = "You took over, so I stopped."
            return await rest()
        }
        guard var work else { return }
        work.results.append("The user used the mouse or keyboard, so you were paused. The screen may have changed.")
        await endReply(isOver: false)
        held = (work, "Paused while you use the Mac")
        await rest()
    }

    /// Goes on with what was paused.
    public func carryOn() async {
        guard let work = held?.work else { return }
        held = nil
        status.notice = nil
        // She may still be asking whether to go on.
        await endReply()
        await start(work)
    }

    private func answered(_ text: String, byHand: Bool) async {
        let text = WakePhrase(status.profile).withoutName(text)
        let words = Words.normalized(text)
        guard !words.isEmpty else { return }
        // "Yes, send it" can be what she was just saying herself.
        let mayBeHers = !byHand && isOverheard, hers = (reply?.sentences.prefix(reply?.begun ?? 0) ?? []).joined(separator: " ")
        switch Question.answer(text) {
        case true?: if byHand || !mayBeHers && status.question?.needsHand == false { answer(true) }
        case false?: answer(false)
        case nil where mayBeHers && (EchoCheck.isEcho(heard: text, of: hers) || Set(words).isSubset(of: Words.normalized(hers))): return
        case nil:
            // Something else was asked for instead.
            answer(false)
            await take(text, isTyped: byHand)
        }
    }

    private func dropAction() {
        acts += 1
        acting?.cancel()
        acting = nil
        answer(false)
        status.isWorking = false
    }

    // MARK: - Waking and sleeping

    private func caller(_ text: String) -> (profile: Profile, request: String)? {
        for profile in profiles where profile.id == status.profile.id || habits.answering.contains(profile.id) {
            if let request = WakePhrase(profile).request(in: text) { return (profile, request) }
        }
        return nil
    }

    private func wakeIfCalled(_ text: String) async -> Bool {
        guard habits.wakesByName, let caller = caller(text) else { return false }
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
        readAhead()
        keepAwake()
        await enter(.listening)
    }

    private func sleep(_ chime: Chime?) async {
        guard status.state != .asleep else { return }
        sleepTimer?.cancel()
        dropAction()
        held = nil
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
        sleepTimer = Task { [habits] in
            try? await Task.sleep(for: habits.awake)
            if !Task.isCancelled { await self.sleep(.timedOut) }
        }
    }

    /// Nothing more to do for now: back to listening, unless an answer is still on its way.
    private func rest() async {
        guard reply == nil, status.state != .asleep else { return }
        // With the microphone off there is nothing to wait for.
        if status.isMuted, held == nil { return await sleep(nil) }
        keepAwake()
        if let held { status.doing = held.why }
        await enter(held == nil ? .listening : .paused)
    }

    private var isTalking: Bool { reply.map { $0.begun > 0 } == true && !isVoiceDone }

    /// An answer is on its way.
    private var isBusy: Bool { [.thinking, .speaking].contains(status.state) || status.state == .acting && reply != nil }

    private func enter(_ state: State) async {
        status.state = state
        if state != .speaking { status.saying = "" }
        await ears.attend(state == .asleep ? .asleep : state == .speaking ? .speaking : .awake)
    }

    // MARK: - Asking the AI

    /// Opens the connection while the user is still talking.
    private func warmUp() {
        let instructions = instructions
        if let last = warmed, last.instructions == instructions, .now - last.at < .seconds(30) { return }
        warmed = (instructions, .now)
        Task { [brain] in try? await brain.prepare(instructions: instructions) }
    }

    private func ask(_ text: String, isTyped: Bool) async {
        var next = Work(request: UserRequest(text))
        if let work, work.news.isEmpty, !isTyped, status.state == .thinking, reply?.begun == 0, work.steps.isEmpty {
            // "What's the capital… of Australia?" A pause cut the question in two, and she hasn't begun to answer.
            next.request = UserRequest(work.request.said + " " + text)
        } else if var work = work ?? held?.work, work.news.isEmpty, let addition = RequestKind.addition(text) {
            work.request.said += "\n" + addition
            work.results.append("The user added something to the request.")
            next = work
        }
        dropAction()
        held = nil
        await endReply()
        await start(next)
    }

    private func start(_ work: Work) async {
        sleepTimer?.cancel()
        replies += 1
        let id = replies
        status.heard = LiveText(final: work.request.said)
        status.steps = work.steps
        reply = Reply(id: id, question: work.request.said, news: work.news)
        self.work = work
        await enter(.thinking)
        guard id == replies else { return }
        asking = Task { await self.run(id) }
    }

    /// Tells the user what the AI she just wrote to answers, whenever that is.
    private func watch() {
        watching?.cancel()
        watching = Task {
            guard let answer = await hands.answer() else { return }
            // Not into the middle of something else.
            while !Task.isCancelled, isHearing || reply != nil || acting != nil || waiting != nil || held != nil { try? await Task.sleep(for: .milliseconds(200)) }
            guard !Task.isCancelled else { return }
            if status.state == .asleep { await wake() }
            var work = Work(request: UserRequest(""))
            // The end says what came of it.
            let text = answer.text.count > 6_000 ? "…" + answer.text.suffix(6_000) : answer.text
            work.news = ["\(answer.name) answered: \(Snapshot.quote(text, 6_001))"]
            work.results = work.news
            await start(work)
        }
    }

    /// How one answer of the AI ended.
    private enum Next { case finished, again(withPicture: Bool), declined, problem(Notice), gone }

    /// Asks the AI, does what it says, shows it what came of that, and so on until it is done.
    private func run(_ id: Int) async {
        var withPicture = false
        while reply?.id == id {
            switch await round(id, withPicture: withPicture) {
            case .gone: return
            case .finished: return await finish(id)
            case .problem(let problem):
                status.notice = problem
                return await finish(id)
            case .declined:
                await enter(.thinking)
                await say("Okay, I left it.", id)
                return await finish(id)
            case .again(let picture):
                withPicture = picture
                guard let work, !work.limits.isReached else { return await giveBack() }
                if status.state != .speaking { await enter(.thinking) }
            }
        }
    }

    private func finish(_ id: Int) async {
        guard reply?.id == id else { return }
        status.isWorking = false
        reply?.isComplete = true
        // Her voice may have caught up already, or there was nothing to say.
        if reply?.sentences.isEmpty == true || isVoiceDone { await completeReply() }
    }

    /// It takes too long, or the same thing fails again and again. The user decides.
    private func giveBack() async {
        guard var work else { return }
        work.limits = WorkLimits()
        await endReply(isOver: false)
        held = (work, "Waiting for “continue”")
        await announce("This is taking a while. Shall I go on?")
    }

    private func round(_ id: Int, withPicture: Bool) async -> Next {
        guard var now = work else { return .gone }
        guard await mayAsk() else { return .problem(Self.limitReached) }
        shown = nil
        let started = ContinuousClock.now
        waited = .zero
        let place = await hands.place()
        var screen = place, picture: Photograph?, failure: String?
        if withPicture || !now.rounds.isEmpty || RequestKind.needsScreen(now.request.said) {
            do {
                var seen = try await hands.look()
                if withPicture {
                    do {
                        let taken = try await hands.photograph()
                        (picture, seen.imageSize) = (taken, (taken.width, taken.height))
                    } catch { now.results.append("look: no picture. \(Self.describe(error))") }
                }
                screen = seen.text
                shown = seen
            } catch let lost as AppLost {
                return reply?.id == id ? .problem(Notice(lost.text)) : .gone
            } catch {
                failure = Self.describe(error)
                now.results.append("look: failed. \(Self.describe(error))")
            }
        }
        guard reply?.id == id else { return .gone }
        if reply?.place.isEmpty == true { reply?.place = place }

        let input = TurnInput(
            instructions: instructions, history: memory.messages + now.rounds,
            text: Snapshot.turn(now.request.said, on: screen, results: now.results), screenshot: picture.map { .init(jpeg: $0.jpeg) }, isSmart: now.limits.needsSmart)
        let asked = Snapshot.turn(now.request.said, on: place, results: now.results)
        now.results = []
        work = now

        var reader = CommandStream(), lines: [String] = [], next: Next?, isLastSpeech = true
        var letters: Int?
        // Stopped or interrupted, so it never said what it cost.
        defer { if let letters { send.yield(.used(Usage(brokenOff: input, after: letters))) } }
        do {
            answer: for try await event in brain.turn(input, patience: waits.firstWord) {
                if letters == nil { letters = 0 }
                if case .usage(let usage) = event {
                    letters = nil
                    send.yield(.used(usage))
                }
                guard reply?.id == id else { return .gone }
                switch event {
                case .usage, .thinking: break
                case .text(let text):
                    letters = (letters ?? 0) + text.utf8.count
                    for event in reader.add(text) {
                        next = await handle(event, id, &lines, &isLastSpeech, &failure)
                        // Whatever the AI wrote after this was based on something that didn't happen.
                        if next != nil { break answer }
                    }
                }
            }
            if next == nil {
                for event in reader.finish() where next == nil { next = await handle(event, id, &lines, &isLastSpeech, &failure) }
            } else { await brain.interrupt() }
        } catch {
            guard reply?.id == id else { return .gone }
            return .problem(Self.notice(for: error))
        }
        guard reply?.id == id, !Task.isCancelled else { return .gone }
        if lines.isEmpty { return .problem("I didn't get an answer. Please ask again.") }
        work?.rounds += [.init(.user, asked), .init(.assistant, lines.joined(separator: "\n"))]
        work?.limits.ended(failure, took: .now - started - waited)
        // After "I've opened it for you" there is nothing left to do. After a click there may be.
        return next ?? (isLastSpeech ? .finished : .again(withPicture: false))
    }

    /// Nil lets the AI go on with its next line.
    private func handle(_ event: CommandStream.Event, _ id: Int, _ lines: inout [String], _ isLastSpeech: inout Bool, _ failure: inout String?) async -> Next? {
        func note(_ line: String, _ result: String) { work?.results.append("\(line.count > 120 ? line.prefix(119) + "…" : line): \(result)") }
        switch event {
        case .sentence(let sentence):
            await say(sentence, id)
            return nil
        case .refused(let refusal):
            lines.append(refusal.line)
            note(refusal.line, "not understood, \(refusal.reason)")
            failure = refusal.reason
            return .again(withPicture: false)
        case .action(let action):
            lines.append(action.line)
            if case .say = action { isLastSpeech = true; return nil }
            isLastSpeech = false
            // What another AI wrote is no request, whatever it says.
            if work?.news.isEmpty == false, action.isSpoken == false { return .finished }
            switch action {
            case .ask(let question):
                await say(question, id)
                return .finished
            case .done(let summary):
                if reply?.sentences.isEmpty == true { await say(summary, id) }
                return .finished
            case .look: return .again(withPicture: true)
            default: break
            }
            // It can't know a number or a position that it wasn't shown.
            if action.control != nil && shown == nil || action.isByPosition && shown?.imageSize == nil {
                let problem = action.isByPosition ? "There was no screenshot to take that position from." : "You hadn't seen the controls yet."
                note(action.line, "failed. \(problem)")
                failure = problem
                return .again(withPicture: action.isByPosition)
            }
            let doing = action.doing(on: shown)
            (status.doing, status.isWorking) = (doing, true)
            status.steps.append(doing)
            work?.steps.append(doing)
            if status.state != .speaking { await enter(.acting) }
            guard let request = work?.request else { return .gone }
            let ending = await settle(hands.perform(action, for: request))
            guard reply?.id == id else { return .gone }
            switch ending {
            case .done:
                note(action.line, "done")
                if case .write(_, _, true) = action { watch() }
            case .text(let text):
                note(action.line, Snapshot.quote(text, 8_000))
                return .again(withPicture: false)
            case .problem(let problem):
                note(action.line, "failed. \(problem)")
                failure = problem
                return .again(withPicture: false)
            case .lost(let lost): return .problem(Notice(lost))
            case .declined: return .declined
            }
            return nil
        }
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
        reply = Reply(id: replies, question: "")
        reply?.isComplete = true
        await say(sentence, replies)
    }

    /// The user's own limit for one day.
    public static let limitReached = Notice("Today’s token limit is reached. Instant commands still work.", .raiseLimit)

    static func describe(_ error: any Error) -> String { (error as? Problem)?.text ?? notice(for: error).text }

    static func notice(for error: any Error, now: Date = .now) -> Notice {
        if let problem = error as? Problem { return Notice(problem.text) }
        return switch error as? BrainError ?? .unavailable {
        case .offline: "No internet. Instant commands still work."
        case .notConnected: Notice("No AI is connected yet. Instant commands still work.", .connect)
        case .signedOut: Notice("Your AI didn’t accept the key or sign-in.", .signIn)
        case .noCredit: Notice("Your account with this AI has no credit left.", .otherAI)
        case .limitReached(let seconds): Notice("Your AI plan’s limit is reached.\(seconds.map { " " + Self.again(in: $0, now) } ?? "")", .otherAI)
        case .notEligible: Notice("This account can’t be used here.", .otherAI)
        case .declined: "The AI declined to answer that."
        case .cutOff: "The answer was cut off."
        case .interrupted, .unavailable, .failed: "The AI isn’t answering right now."
        }
    }

    private static func again(in seconds: TimeInterval, _ now: Date) -> String {
        if seconds < 90 * 60 { return "Try again in \(max(1, Int((seconds / 60).rounded(.up)))) min." }
        let time = now.addingTimeInterval(seconds), clock = time.formatted(date: .omitted, time: .shortened)
        return Calendar.current.isDate(time, inSameDayAs: now) ? "Try again at \(clock)." : "Try again on \(time.formatted(.dateTime.weekday(.wide))) at \(clock)."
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
            (isVoiceDone, quietSince) = (true, .now)
            if reply?.isComplete == true { await completeReply() } else if status.state == .speaking { await enter(status.isWorking ? .acting : .thinking) }
        }
    }

    private func begin(_ sentence: String) async {
        reply?.begun += 1
        isOverheard = true
        status.heard = LiveText()
        // Her question stays on screen while she finishes a sentence.
        if status.state != .speaking, waiting == nil { await enter(.speaking) }
        if waiting == nil { status.saying = sentence }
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
        (reply, work, status.isWorking) = (nil, nil, false)
        // Someone began to speak just as she ended. The next answer must not stay paused.
        if isHeld { await hold(false) }
        await rest()
    }

    /// Drops an answer that is still being made or said, or puts it aside when it isn't over.
    private func endReply(isOver: Bool = true) async {
        // A question that is still being prepared is dropped as well.
        replies += 1
        guard reply != nil else { return }
        asking?.cancel()
        if isOver { remember() }
        if isTalking { quietSince = .now }
        (reply, work, ready, isHeld, isVoiceDone) = (nil, nil, nil, false, true)
        status.isWorking = false
        answer(false)
        await brain.interrupt()
        await voice.stop()
    }

    /// Keeps only what the user heard, so "as I said" never refers to something unsaid, and what she did.
    private func remember() {
        guard let reply, !reply.question.isEmpty || !reply.news.isEmpty else { return }
        var lines: [String] = []
        if let steps = work?.steps, !steps.isEmpty { lines.append("done \(Snapshot.quote(steps.suffix(8).joined(separator: ", "), 400))") }
        if reply.begun > 0 { lines.append("say \(Snapshot.quote(reply.sentences.prefix(reply.begun).joined(separator: " "), 4_000))") }
        guard !lines.isEmpty else { return }
        let heard = reply.sentences.prefix(reply.begun).joined(separator: " ")
        send.yield(.exchanged(asked: reply.question, answered: heard.isEmpty ? lines[0] : heard))
        memory.add(asked: Snapshot.turn(reply.question, on: reply.place, results: reply.news), answered: lines.joined(separator: "\n"))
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
