import Foundation
import os
import SamanthaBrain
import SamanthaCore

private let sessionLog = Logger.samantha("session")

public actor Session {
    public enum State: Equatable, Sendable { case asleep, listening, thinking, acting, speaking, needsYou, paused }

    public struct Notice: Equatable, Sendable, ExpressibleByStringLiteral {
        public enum Remedy: Sendable { case dismiss, raiseLimit, connect, changeKey, addCredit, aiSettings }
        public let text: String
        public let remedy: Remedy

        public init(_ text: String, _ remedy: Remedy = .dismiss) { (self.text, self.remedy) = (text, remedy) }
        public init(stringLiteral text: String) { self.init(text) }
    }

    public struct Status: Equatable, Sendable {
        public var state = State.asleep
        public var profile: Profile
        public var heard = LiveText()
        public var saying = ""
        public var notice: Notice?
        public var isMuted = false, hears = true
        public var question: Question?
        public var questions = 0
        public var answerBy: Date?
        public var isAskingAloud = false
        public var doing = ""
        public var steps: [String] = []
        public var isWorking = false

        public init(profile: Profile) { self.profile = profile }
    }

    public enum Chime: Sendable { case awake, asleep, skipped, stopped, timedOut, question }
    public enum SleepReason: String, Sendable { case asked, goodbye, menu, screenLocked, wakePhraseTrial, muted, timedOut, notCalled }
    public enum Update: Equatable, Sendable {
        case status(Status)
        case chime(Chime)
        case used(Usage)
        case happened(Moment)
        case conversationEnded
        case face(FaceWish)
    }

    public struct Habits: Equatable, Sendable {
        public var answering: Set<String> = []
        public var wakesByName = true
        public var awake = Duration.seconds(300)
        public var mayBeInterrupted = true
        public var mayRunCommands = false
        public var writesIn: String?
        public var learns = true
        public init() {}
    }

    public struct Waits: Sendable {
        var memory = Duration.seconds(30 * 60)
        public var answer = Duration.seconds(20)
        public var firstWord = Duration.seconds(8)
        var glance = Duration.milliseconds(400)
        var reading = Duration.seconds(4)
        var follows = Duration.seconds(10)
        var apart = Duration.seconds(4 * 3_600)
        var quiet = Duration.seconds(2)
        var face = Duration.seconds(3)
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
    private let limits: WorkLimits
    private let history: History?
    private let lessons: Lessons?
    private let mayAsk: @Sendable () async -> Bool

    private var status: Status {
        didSet { if status != oldValue { send.yield(.status(status)) } }
    }
    private var memory = Memory()
    private var lastDone: InstantCommand?
    private var sleepTimer: Task<Void, Never>?
    private var sleepsAt: ContinuousClock.Instant?
    private var memoryTimer: Task<Void, Never>?
    private var greets: Task<Void, Never>?
    private var spokeAt: Date?
    private let openedAt: Date
    private let date: @Sendable () -> Date
    private var isWakeCertain = true
    private var askedOnceMore: Int?
    private var unread: (said: Said, reading: Task<Void, Never>)?

    private var acting: Task<Void, Never>?
    private var acts = 0
    private var waiting: (answer: CheckedContinuation<Verdict, Never>, timer: Task<Void, Never>, since: ContinuousClock.Instant)?

    private enum Verdict {
        case yes, no, other, silence
        var kept: String { switch self { case .yes: "Yes"; case .no: "No"; case .other, .silence: "No answer" } }
    }
    private struct TurnedDown {
        let message: Question
        var said = "", meaning: HeardAnswer.Meaning?
    }
    private var turnedDown: TurnedDown?

    private struct Work: Sendable {
        var request: UserRequest
        var rounds: [TurnInput.Message] = []
        var results: [String] = []
        var steps: [String] = []
        var endings: [Int: String] = [:]
        var limits: WorkLimits
        var news: [String] = []
        var isNudged = false, isToldEnglish = false, isToldSetting = false
        var learned: String?
        var did: [String] = []
        var isFailing = false
        var hasActed = false
        var problem: String?
        var isAsking = false
        var isSecret = false
        var screen = ""
        var place = ""
        var lastSeen = "", left: Int?
        var doneNow: [Action] = []
        var doneOnScreen: [Action] = []
        var told: [Action] = []
        var avoided: [(action: Action, question: Question)] = []
        var toldOnce: Set<Question> = []
        var allowed: Set<Question> = []
        var isTyped = false
        var heard = ""
        var parting: SpokenControl?
        var tried: String?
        var stoppedFor = ""
        mutating func leave(for place: String) {
            defer { self.place = place }
            guard place != self.place, let last = rounds.lastIndex(where: { $0.role == .user }) else { return }
            rounds[last] = .init(.user, lastSeen, screenshot: rounds[last].screenshot)
            left = last
        }
        mutating func forgetPictures() { for index in rounds.indices where index != left { rounds[index].screenshot = nil } }
        var ended: [String] { steps.indices.map { endings[$0] ?? "\(steps[$0]) (cut off, so it may not have happened)" } }
    }
    private struct Held: Sendable {
        let work: Work, place: String
    }
    private var work: Work?
    private var shown: Snapshot?
    private var pictured: (width: Int, height: Int)?
    private var secretAsked: (asked: Secret.Asked, lines: Int)?
    private var saidBeforeRound = 0
    private var held: Held?
    private var waited = Duration.zero

    private struct Before: Sendable {
        let work: Work?
        let held: Held?
        let glide: InstantCommand?
        let memory: Memory
        let said: Moment
        var stopped: Work? { held?.work ?? work.flatMap { $0.stoppedFor.isEmpty ? nil : $0 } }
    }

    private struct Reply {
        let id: Int
        let question: String
        var news: [String] = []
        var place = ""
        var sentences: [String] = []
        var heard: [String] = []
        var isComplete = false
        var isUnheard = false
        var before: Before?
        var isHers = false
        var hasSpoken = false
        var spoken: String { heard.joined(separator: " ") }
        var given: String { isUnheard ? sentences.joined(separator: " ") : spoken }
    }
    private var reply: Reply?
    private var replies = 0
    private var asking: Task<Void, Never>?
    private var watching: Task<Void, Never>?
    private var isHearing = false, isFaceUp = false, isCovered = false
    private var device: String?
    private var own: [OwnSetting] = []
    private let settings: @Sendable () async -> [OwnSetting]
    private var warmed: (instructions: String, tools: Toolset, at: ContinuousClock.Instant)?
    private var given = 0, glides = 0
    private var isVoiceDone = true
    private var questionsAloud: [(sentence: String, number: Int)] = []
    private var readingQuestion: Int?
    private var quietSince: ContinuousClock.Instant?
    private var turn: (at: ContinuousClock.Instant, was: String)?
    private var isOverheard = false
    private var lastSpoken = ""
    private var isFollowingHer = false
    private var ignoredAt: ContinuousClock.Instant?
    private var began = "", beganAt: ContinuousClock.Instant
    private var isNamed = false
    private var hasAsked = false
    private let clock: Timekeeper
    private var isHeld = false
    private var ready: String?

    public init(
        profiles: [Profile], active: Profile, habits: Habits = Habits(), brain: any Brain, voice: any Voice, ears: any Ears,
        hands: any Hands, waits: Waits = Waits(), limits: WorkLimits = WorkLimits(), history: History? = nil, lessons: Lessons? = nil,
        clock: Timekeeper = Timekeeper(), date: @escaping @Sendable () -> Date = { .now }, mayAsk: @escaping @Sendable () async -> Bool = { true },
        settings: @escaping @Sendable () async -> [OwnSetting] = { [] }
    ) {
        (self.clock, self.settings, self.date, openedAt, beganAt) = (clock, settings, date, date(), clock.now())
        (self.profiles, self.habits, self.brain, self.voice, self.ears) = (profiles, habits, brain, voice, ears)
        (self.hands, self.waits, self.limits, self.history, self.lessons, self.mayAsk) = (hands, waits, limits, history, lessons, mayAsk)
        status = Status(profile: active)
        (updates, send) = AsyncStream.makeStream()
    }

    public static func isComplete(_ text: String, profiles: [Profile]) -> Bool {
        let spoken = profiles.lazy.compactMap { WakePhrase($0).request(in: text) }.first ?? text
        if profiles.contains(where: { SpokenControl.parse(spoken, active: $0, all: profiles) != nil }) { return true }
        return InstantCommand.parse(spoken)?.isWhole ?? false
    }

    public func listen() async {
        status.notice = nil
        guard waiting == nil else { return }
        await endReply()
        if status.state == .asleep {
            await ears.startOver()
            isHearing = false
        }
        await wake()
    }

    public func finishTalking() async { await ears.finishNow() }

    public func typed(_ text: String) async { await typed(text, from: .mac) }

    public func fromPhone(_ text: String) async { await typed(text, from: .phone) }

    public func answerFromPhone(_ yes: Bool, to question: Int, faceID: Bool) {
        guard !yes || faceID || status.question?.needsFaceID == false else { return }
        answer(yes, to: question)
    }

    private func typed(_ text: String, from place: UserRequest.Place) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if waiting != nil { return await answered(text, byHand: place == .mac, isTyped: true, from: place) }
        if !isBusy { await wake() }
        await take(text, isTyped: true, isForHer: true, from: place)
    }

    public func stop() async {
        let wasBusy = isAtWork
        stopWatching()
        dropAction()
        letGo()
        await endReply()
        if wasBusy { send.yield(.chime(.stopped)) }
        await rest()
    }

    private func skipping() async {
        if status.state == .speaking { await skip() } else { await rest() }
    }

    private func skip() async {
        send.yield(.chime(.skipped))
        await hold(false)
        await voice.skip()
    }

    public func dismiss() { status.notice = nil }

    public func changedAI() {
        warmed = nil
        if status.state != .asleep { warmUp() }
    }

    public func hears(_ on: Bool, isMuted: Bool) async {
        guard on != status.hears || isMuted != status.isMuted else { return }
        (status.hears, status.isMuted, status.heard) = (on, isMuted, LiveText())
        if !on, status.state == .listening { await sleep(nil, because: .muted) }
    }

    public func sleep(because reason: SleepReason = .asked) async {
        stopWatching()
        await sleep(.asleep, because: reason)
    }

    public func use(_ id: String) async {
        guard let profile = profiles.first(where: { $0.id == id }), profile != status.profile else { return }
        status.profile = profile
        warmUp()
    }

    public func use(_ habits: Habits) {
        guard habits != self.habits else { return }
        self.habits = habits
        if status.state == .listening { keepAwake() }
    }

    public func setProfiles(_ new: [Profile]) {
        profiles = new
        guard let now = new.first(where: { $0.id == status.profile.id }) ?? new.first, now != status.profile else { return }
        status.profile = now
        if status.state != .asleep { warmUp() }
    }

    public func tryVoice(_ sentence: String, _ name: String) async {
        await endReply()
        await rest()
        given += 1
        await voice.say(sentence, as: name)
    }

    private var remembered = ""
    private var instructions: String {
        let text = Instructions.text(for: status.profile, writesIn: habits.writesIn, settings: own)
        return remembered.isEmpty ? text : text + "\n\n" + remembered
    }

    private var tools: Toolset { habits.mayRunCommands ? .macAndShell : .mac }

    public func remember(_ notes: String) { remembered = notes }

    public func showsFace(_ isUp: Bool) { isFaceUp = isUp }
    public func wearsCover(_ isUp: Bool) { isCovered = isUp }
    public func isUsed(from device: String?) { self.device = device }

    public func heard(_ event: HearingEvent, from place: UserRequest.Place = .mac) async {
        switch event {
        case .started:
            isOverheard = place == .mac && mayStillHearHerself
            lineBegan()
            isHearing = true
            guard status.state != .asleep else { return }
            readAhead()
            sleepTimer?.cancel()
            if isBusy, habits.mayBeInterrupted || !isTalking { await hold(true) }
            warmUp()
        case .partial(let live):
            if status.state == .asleep {
                guard await wakeIfCalled(live.text, isUnfinished: true) else { return }
                isWakeCertain = false
                warmUp()
            }
            sleepTimer?.cancel()
            if status.state == .listening { status.heard = withoutWakePhrase(live) }
        case .paused: if status.state != .asleep { readAhead() }
        case .finished, .nothing:
            isHearing = false
            if case .finished(let text, _) = event { await finished(text, from: place) } else { await goOn() }
            if isHeld, !isHearing { await hold(false) }
        case .failed(let problem): failed(Notice("My ears failed: \(problem)"))
        }
    }

    private func goOn() async {
        status.heard = LiveText()
        if waiting == nil, acting == nil, !isBusy { await rest() }
    }

    private func failed(_ notice: Notice) {
        guard status.notice != notice else { return }
        status.notice = notice
        happened(.failed, notice.text)
    }

    static let saidHerName = "The user said your name, so this is for you."
    static let spokeOnThePhone = "The user spoke into their paired device, so this is for you."
    static let leftOutHerName = " They didn't say your name. Settle first who they were talking to: you, or a person in the room or on the phone. If it was a person, call ignore and write nothing."
    static let whileFaceToFace = " Words about when you come up, go away or show your work are for you."

    private func you(from place: UserRequest.Place) -> String {
        let device = device.map { ", \(Snapshot.quote($0, 60))," } ?? ""
        return (isFaceUp ? "You are Face to Face now." : "You are not Face to Face now.") + (place == .phone ? " The user is at their paired device\(device) not at this Mac." : isCovered ? " The cover is up, so nobody is at this Mac." : " The user is at this Mac.")
    }

    private func tookTurn(_ was: String? = nil) {
        turn = (clock.now(), was ?? (status.state == .asleep ? "you woke" : hasAsked ? "your question" : "your last turn"))
        ignoredAt = nil
    }

    private func lineBegan() {
        beganAt = clock.now()
        isFollowingHer = isTalking || ignoredAt == nil && turn.map { clock.now() - $0.at < waits.follows } ?? false
        began = whenBegun
    }

    private var whenBegun: String {
        if isTalking { return "The user began while you were speaking." }
        if isAtWork { return "The user began while you were in the middle of a task." }
        guard let turn else { return "" }
        let now = clock.now(), since = { (then: ContinuousClock.Instant) in "\((now - then).components.seconds) seconds after" }
        return "The user began " + (ignoredAt.map { since($0) + " a line you ignored, whose talk may still be going on, and " } ?? "") + since(turn.at) + " \(turn.was)."
    }

    private var isGliding: Bool { isAtWork && lastDone?.glide != nil }

    private func readAhead() {
        guard !isGliding else { return }
        Task { [hands] in await hands.prepare() }
    }

    private func finished(_ text: String, from place: UserRequest.Place) async {
        isNamed = caller(text) != nil || WakePhrase(status.profile).isNamed(in: text)
        let isWaking = status.state == .asleep || !isWakeCertain
        if status.state == .asleep {
            guard await wakeIfCalled(text) else { return }
        } else if waiting != nil {
            return await answered(caller(text)?.request ?? text, byHand: false, from: place)
        } else if !isWakeCertain, caller(text) == nil {
            isWakeCertain = true
            return await sleep(nil, because: .notCalled)
        } else if status.state != .speaking {
            await useCalledProfile(text)
        }
        isWakeCertain = true
        let called = caller(text), isCalled = called != nil
        if let called, isWaking || isOnlyCalled(text) || WakePhrase(called.profile).isGreeted(in: text), !hasOwnChime(control(in: called.request, isForHer: true)) {
            send.yield(.chime(.awake))
        }

        if isTalking, !habits.mayBeInterrupted, !isCalled, SpokenControl.parse(text, active: status.profile, all: profiles) == nil {
            status.heard = LiveText()
            return
        }
        let isReplying = reply != nil, words = Words.normalized(text)
        let said = reply?.spoken ?? (place == .mac && isOverheard ? lastSpoken : "")
        let mayAnswer = said.contains("?") && words.count <= 4
        let isEcho = EchoCheck.isEcho(heard: text, of: said)
        let isUnmeant = isReplying ? isEcho || Self.nods.contains(words.joined(separator: " "))
            : (isEcho || EchoCheck.isEnd(heard: text, of: said)) && SpokenControl.parse(text, active: status.profile, all: profiles) == nil
        if !mayAnswer, isUnmeant {
            status.heard = LiveText()
            if !isReplying { await rest() }
            return
        }
        if isReplying { await useCalledProfile(text) }

        guard let request = caller(text)?.request ?? Optional(text), !Words.normalized(request).isEmpty else {
            if reply != nil { await endReply() }
            status.heard = LiveText()
            tookTurn("the user called you")
            await rest()
            return isCalled ? greetWhenQuiet(text, from: place) : ()
        }
        await take(request, isForHer: place == .phone || isFollowingHer || isNamed, from: place)
    }

    private func lastSpoke() async -> Date? {
        let last = if let spokeAt { spokeAt } else { await history?.last(.reply, before: openedAt) }
        return last.flatMap { .seconds(date().timeIntervalSince($0)) >= waits.apart ? $0 : nil }
    }

    static let greetsCaller = "They only said your name now. Greet them for this time of day, by a name you may call them, and ask how their day is going or was."
    static let greetsFirst = "Your first words now are a greeting for this time of day with a name you may call them, like “Good evening, Amy.”, and what they asked comes right after it. "
        + "In a task, done begins with the greeting. Don't ask about their day."

    private func isOnlyCalled(_ said: String) -> Bool { caller(said).map { Words.normalized($0.request).isEmpty } ?? false }

    private func greeting(for said: String) async -> String {
        guard reply?.hasSpoken == false, let last = await lastSpoke() else { return "" }
        return "You last spoke to the user \(LocalTime.apart(last, date())) ago, on \(LocalTime.now(last)). \(isOnlyCalled(said) ? Self.greetsCaller : Self.greetsFirst)"
    }

    private func greetWhenQuiet(_ called: String, from place: UserRequest.Place) {
        greets?.cancel()
        greets = Task {
            guard await lastSpoke() != nil else { return }
            repeat { try? await clock.sleep(waits.quiet) } while isHearing && !Task.isCancelled
            guard !Task.isCancelled, status.state == .listening, !isAtWork else { return }
            await ask(called, isTyped: false, isAnswer: false, from: place)
        }
    }

    private static let nods: Set<String> = [
        "yeah", "yes", "yep", "ok", "okay", "mm", "mhm", "mm hmm", "mmhmm", "hmm", "hm", "uh huh", "right", "sure", "i see", "oh", "ah", "uh", "um",
    ]

    private func control(in text: String, isForHer: Bool) -> SpokenControl? {
        let control = SpokenControl.parse(text, active: status.profile, all: profiles)
        return switch control {
        case .sleep where !isForHer: nil
        case .stop where !isForHer && !isAtWork: nil
        case .face(.goAway) where !isForHer, .face(.show) where !isForHer && !isFaceUp, .face(.hide) where !isFaceUp, .face(.justHer) where !isFaceUp: nil
        default: control
        }
    }

    private func take(_ text: String, isTyped: Bool = false, isForHer: Bool, from place: UserRequest.Place) async {
        greets?.cancel()
        let isAnswer = answers(text)
        status.notice = nil
        status.heard = LiveText(final: text)
        let profile = status.profile, words = WakePhrase(profile).withoutName(text)
        if isGliding, Glide.isPaused(by: words) { return await stop() }
        let control = control(in: text, isForHer: isForHer)
        switch control {
        case .stop: return await stop()
        case .sleep, .face: return await follow(control)
        case .skip: return await skipping()
        case .carryOn where held != nil: return await carryOn(from: place)
        case .carryOn where reply != nil: return await hold(false)
        case .switchTo(let id):
            await endReply()
            await use(id)
            let name = status.profile.callsYou.first.map { ", \($0)" } ?? ""
            return await announce("\(status.profile.name) here\(name).")
        case .carryOn, nil: break
        }

        if let command = InstantCommand.parse(words).flatMap({ $0.resolved(after: lastDone) }), isForHer || !command.protects, command != .leaving || !isCovered {
            if command == .cover, work != nil { return await cover(during: UserRequest(text, from: place), saying: words, isTyped: isTyped) }
            if command == .leaving, reply?.isComplete == false, let work { await setAside(work, because: Self.leaving) } else { await endReply() }
            let did = command == .leaving ? Action.cover.did(on: nil) : words
            let saying = isAnswer || Secret.isMentioned(in: words) ? Secret.notKept : did.prefix(1).uppercased() + did.dropFirst()
            return await act(command, UserRequest(text, from: place), saying: saying, isTyped: isTyped, isAnswer: isAnswer)
        }
        if held != nil, let goesOn = Question.answer(text) {
            if goesOn { return await carryOn(from: place) }
            letGo()
            return await rest()
        }
        await ask(words.isEmpty ? text : words, isTyped: isTyped, isAnswer: isAnswer, parting: isForHer ? nil : self.control(in: text, isForHer: true), from: place)
    }

    private func hasOwnChime(_ control: SpokenControl?) -> Bool {
        switch control {
        case .sleep, .face(.goAway): true
        case .stop: isAtWork
        case .skip: status.state == .speaking
        default: false
        }
    }

    private func follow(_ control: SpokenControl?) async {
        switch control {
        case .sleep:
            if isFaceUp { send.yield(.face(.rest)) }
            await sleep(because: .goodbye)
        case .face(let wish):
            send.yield(.face(wish))
            tookTurn()
            if wish == .goAway { await sleep(because: .goodbye) } else { await goOn() }
        default: await rest()
        }
    }

    static let notFaceToFace = "The screen didn't change. Face to Face stays away during setup, while a permission is missing, and while the user types to you."
    static let staysAway = "Not possible now, and no setting changes that: the user is at their device, and Face to Face is only for someone at this Mac. Tell them so in one sentence."

    private func carryOut(_ wish: FaceWish) async -> String? {
        guard work?.request.place != .phone else { return Self.staysAway }
        let isUp = wish == .show, asked = clock.now()
        send.yield(.face(wish))
        while isFaceUp != isUp, clock.now() - asked < waits.face, !Task.isCancelled { try? await clock.sleep(.milliseconds(50)) }
        return isFaceUp == isUp ? nil : Self.notFaceToFace
    }

    private enum Ending: Equatable {
        case done, landed(String), text(String), problem(String, hint: String), lost(String), declined(String), allowedBefore(Question), doneBefore(String), stopped(isBegun: Bool), avoidable(String)
        var isDone: Bool { switch self { case .done, .landed, .text: true; default: false } }
    }

    private func act(_ command: InstantCommand, _ request: UserRequest, saying words: String, isTyped: Bool = false, isAnswer: Bool = false) async {
        dropAction()
        sleepTimer?.cancel()
        hasAsked = false
        let id = acts, turn = replies, isKeptInMemory = !words.isEmpty && words != Secret.notKept && !Secret.isPrivate(request.said)
        if command.glide != nil { lastDone = command }
        let (moment, end) = AsyncStream.makeStream(of: Never.self)
        acting = Task {
            let ending = await self.settle(self.performing(isGlide: command.glide != nil) { await self.hands.perform(command, for: request) })
            if case .problem(let problem, _) = ending, command.mayMeanMore {
                await self.handOver(request, id, tried: problem, isTyped: isTyped, isAnswer: isAnswer)
            } else {
                if !words.isEmpty { self.record(ending, words) }
                let isKept = id == self.acts && ending.isDone
                if isKept, turn == self.replies { self.lastDone = command.repeatable(after: self.lastDone) }
                await self.acted(ending, id)
                if case .problem(let problem, _) = ending, command.protects { await self.announce(problem) } else if id == self.acts, self.held?.work.stoppedFor == Self.leaving { await self.carryOn(from: request.place) }
                if isKept, isKeptInMemory, command.glide == nil { await self.remember(instant: request, saying: words) }
            }
            end.finish()
        }
        if let glide = command.glide {
            await isStillActing(id, Action.glide(control: nil, glide).doing(on: nil))
            if isKeptInMemory { await remember(instant: request, saying: words) }
            return
        }
        Task {
            try? await clock.sleep(.milliseconds(250))
            await self.isStillActing(id, "Working on it")
            end.finish()
        }
        for await _ in moment {}
    }

    private func cover(during request: UserRequest, saying words: String, isTyped: Bool) async {
        let ending = await settle(await hands.perform(InstantCommand.cover, for: request))
        if case .problem(let problem, _) = ending { return await ask(words, isTyped: isTyped, isAnswer: false, tried: problem, from: request.place) }
        record(ending, words)
        await goOn()
    }

    private func happened(_ kind: Moment.Kind, _ text: String, detail: String? = nil) {
        let isHidden = work?.isSecret == true && (kind == .reply || kind == .question)
        send.yield(.happened(Moment(kind, isHidden ? Secret.notKept : text, detail: detail, by: status.profile.name)))
    }

    private func wasHers() {
        guard let said = reply?.before?.said, reply?.isHers == false else { return }
        reply?.isHers = true
        hasAsked = false
        send.yield(.happened(said))
    }

    static let answerLines = 3

    private func answers(_ text: String) -> Bool {
        guard let secretAsked else { return false }
        let isAnswer = Secret.answers(text, secretAsked.asked)
        self.secretAsked = isAnswer || secretAsked.lines <= 1 ? nil : (secretAsked.asked, secretAsked.lines - 1)
        return isAnswer
    }

    static let cutOff = "It was cut off, so it may not have happened."

    private func record(_ ending: Ending, _ done: String) {
        switch ending {
        case .done, .landed, .text: happened(.did, done)
        case .problem(let problem, _), .lost(let problem): happened(.failed, done, detail: problem)
        case .stopped(isBegun: true): happened(.failed, done, detail: Self.cutOff)
        case .declined, .allowedBefore, .doneBefore, .stopped, .avoidable: break
        }
    }

    private func remember(instant request: UserRequest, saying words: String) async {
        let place = await hands.place()
        memory.add(asked: Snapshot.turn(request.said, on: place, at: date()), answered: "done \(Snapshot.quote(words, 400))", replacingTheSame: true)
    }

    private func handOver(_ request: UserRequest, _ id: Int, tried: String, isTyped: Bool, isAnswer: Bool) async {
        guard id == acts else { return }
        acting = nil
        await ask(request.said, isTyped: isTyped, isAnswer: isAnswer, tried: tried, from: request.place)
    }

    private func acted(_ ending: Ending, _ id: Int) async {
        guard id == acts else { return }
        acting = nil
        status.isWorking = false
        tookTurn()
        switch ending {
        case .problem(let problem, _), .lost(let problem): status.notice = Notice(problem)
        case .done, .landed, .text, .declined, .allowedBefore, .doneBefore, .stopped, .avoidable: break
        }
        await rest()
    }

    private func isStillActing(_ id: Int, _ doing: String) async {
        guard id == acts, acting != nil, waiting == nil else { return }
        (status.doing, status.isWorking, status.steps) = (doing, true, [])
        await enter(.acting)
    }

    private func settle(_ outcome: ActionOutcome, avoiding: (Question) async -> Ending? = { _ in nil }) async -> Ending {
        var outcome = outcome, allowed: [Question] = []
        while true {
            switch outcome {
            case .done, .landed, .text:
                work?.allowed.formUnion(allowed)
                return switch outcome { case .landed(let place): .landed(place); case .text(let text): .text(text); default: .done }
            case .problem(let problem, let hint): return .problem(problem, hint: hint)
            case .lost(let lost): return .lost(lost)
            case .doneBefore(let why): return .doneBefore(why)
            case .stopped(let isBegun): return .stopped(isBegun: isBegun)
            case .question(let question, let go):
                guard question.isMessage || work?.allowed.contains(question) != true else { return .allowedBefore(question) }
                if let ending = await avoiding(question) { return ending }
                guard let verdict = await verdict(on: question) else { return .declined(Self.left(question, .other)) }
                happened(.question, question.text, detail: verdict.kept)
                guard verdict == .yes, !Task.isCancelled else { return .declined(Self.left(question, verdict)) }
                if question.isMessage { turnedDown = nil }
                allowed.append(question)
                await enter(.acting)
                outcome = await go()
            }
        }
    }

    private func verdict(on question: Question) async -> Verdict? {
        while waiting != nil, !Task.isCancelled { try? await clock.sleep(.milliseconds(50)) }
        guard !Task.isCancelled else { return nil }
        sleepTimer?.cancel()
        let asked = clock.now(), isAloud = reply != nil || question.isOffer
        defer { waited += clock.now() - asked }
        status.questions += 1
        return await withCheckedContinuation { answer in
            waiting = (answer, waitForAnswer(whileReading: isAloud), asked)
            (status.question, status.isAskingAloud, status.saying, status.state) = (question, isAloud, "", .needsYou)
            send.yield(.chime(.question))
            Task { [ears] in await ears.attend(.awake) }
            Task { await self.ask(aloud: question) }
        }
    }

    private static let longestReading = Duration.seconds(60)

    private func waitForAnswer(whileReading: Bool = false) -> Task<Void, Never> {
        let wait = whileReading ? waits.answer + Self.longestReading : waits.answer
        status.answerBy = whileReading ? nil : Date.now.addingTimeInterval(wait.milliseconds / 1_000)
        return Task {
            try? await clock.sleep(wait)
            if !Task.isCancelled { self.answer(.silence) }
        }
    }

    private func restartWait(whileReading: Bool) {
        guard let (answer, timer, since) = waiting else { return }
        timer.cancel()
        waiting = (answer, waitForAnswer(whileReading: whileReading), since)
    }

    private func ask(aloud question: Question) async {
        guard status.isAskingAloud, waiting != nil, status.question == question else { return }
        questionsAloud.append((question.spoken, status.questions))
        await sayMore(question.spoken)
    }

    public func answer(_ yes: Bool, to question: Int) {
        guard waiting != nil, question == status.questions, !yes || couldBeRead(by: clock.now()) else { return }
        answer(yes ? .yes : .no)
    }

    private func couldBeRead(by moment: ContinuousClock.Instant) -> Bool { waiting.map { moment - $0.since >= waits.glance } ?? false }

    private func answer(_ verdict: Verdict) {
        unread?.reading.cancel()
        unread = nil
        guard let (answer, timer, _) = waiting else { return }
        if verdict == .no, let question = status.question, question.isMessage { turnedDown = TurnedDown(message: question) }
        timer.cancel()
        waiting = nil
        if readingQuestion == status.questions {
            readingQuestion = nil
            Task { [voice] in await voice.skip() }
        }
        (status.question, status.answerBy) = (nil, nil)
        answer.resume(returning: verdict)
    }

    public func userTookOver() async {
        guard status.isWorking, waiting == nil else { return }
        if acting != nil {
            dropAction()
            status.notice = "You took over, so I stopped."
            return await rest()
        }
        guard var work else { return }
        work.results.append("The user used the mouse or keyboard, so you were paused. The screen may have changed.")
        await setAside(work, because: Self.tookOver)
        if isHearing { return await rest() }
        await announce(Self.pausedForYou)
    }

    private func setAside(_ work: Work, because why: String) async {
        var work = work
        (work.stoppedFor, work.limits) = (why, limits)
        let place = reply?.place ?? ""
        await endReply(isOver: false)
        held = Held(work: work, place: place)
    }

    private func letGo() {
        guard let left = held else { return }
        held = nil
        memory.add(
            asked: Snapshot.turn(left.work.request.said, on: left.place, at: date()),
            answered: "done \(Snapshot.quote((left.work.ended + [Self.notFinished]).joined(separator: ", "), 8_000))")
    }

    func carryOn(from place: UserRequest.Place = .mac) async {
        guard var work = held?.work else { return }
        work.request.isAlso(from: place)
        held = nil
        status.notice = nil
        await endReply()
        await start(work)
    }

    private struct Said {
        var text: String, isUnsure: Bool, isPlain = true
        let byHand: Bool, isTyped: Bool, place: UserRequest.Place
    }

    static let needsAClick = "This one needs a click."

    private func answered(_ text: String, byHand: Bool, isTyped: Bool = false, from place: UserRequest.Place) async {
        let text = WakePhrase(status.profile).withoutName(text), words = Set(Words.normalized(text))
        guard let question = status.question, !words.isEmpty else { return }
        let mayBeHers = !byHand && place == .mac && isOverheard
        var said = Said(text: text, isUnsure: mayBeHers || !isTyped && !couldBeRead(by: beganAt), byHand: byHand, isTyped: isTyped, place: place)
        let hers = reply?.spoken ?? question.spoken, control = SpokenControl.parse(text, active: status.profile, all: profiles)
        if control == .stop, held != nil { return await stop() }
        let plain = control == .carryOn && !Question.asks(text) ? true : question.answer(text)
        if said.isUnsure, plain == true { return mayBeHers && EchoCheck.isHers(yes: text, of: hers) ? () : askOnceMore() }
        if mayBeHers, plain == nil, EchoCheck.isEcho(heard: text, of: hers) || words.isSubset(of: Words.normalized(hers)) { return }
        if let plain, !plain || unread == nil { return await settle(said, plain ? .yes : .no, question) }
        if let unread { (said.text, said.isUnsure) = ("\(unread.said.text) \(text)", said.isUnsure || unread.said.isUnsure) }
        said.isPlain = false
        unread?.reading.cancel()
        restartWait(whileReading: isTalking)
        unread = (said, Task { [said] in
            let meaning = await reading(of: said.text, to: question)
            while isHearing, !Task.isCancelled { try? await clock.sleep(.milliseconds(50)) }
            guard !Task.isCancelled else { return }
            unread = nil
            switch meaning {
            case .yes where said.isUnsure, .maybe where said.isUnsure || askedOnceMore != status.questions: askOnceMore()
            default: await settle(said, meaning, question)
            }
        })
    }

    private func reading(of text: String, to question: Question) async -> HeardAnswer.Meaning {
        guard let heard = HeardAnswer(text, to: question), await mayAsk() else { return .other }
        let (answer, used) = await brain.askAside(heard.text, instructions: HeardAnswer.instructions, within: waits.reading, clock: clock)
        send.yield(.used(used))
        return answer.map(heard.meaning) ?? .other
    }

    private func settle(_ said: Said, _ meaning: HeardAnswer.Meaning, _ question: Question) async {
        switch meaning {
        case .yes:
            let needsHand = said.place == .phone ? question.needsFaceID : question.needsHand
            if !needsHand || said.byHand && said.isPlain { answer(.yes) } else { await sayMore(Self.needsAClick) }
        case .no: answer(.no)
        case .maybe, .more, .changes, .other:
            if let work, let step = work.steps.indices.last {
                self.work?.stoppedFor = Self.asked(question)
                self.work?.endings[step] = Self.refused(work.steps[step])
            }
            answer(meaning == .changes ? .no : .other)
            await take(said.text, isTyped: said.isTyped, isForHer: true, from: said.place)
        }
    }

    private func sayMore(_ sentence: String) async {
        guard let id = reply?.id else { return await announce(sentence) }
        await say(sentence, id)
        saidBeforeRound += 1
    }

    static let shallI = "Shall I?"

    private func askOnceMore() {
        let card = status.questions
        guard askedOnceMore != card else { return }
        askedOnceMore = card
        Task {
            while waiting != nil, status.questions == card, mayStillHearHerself || isHearing || unread != nil { try? await clock.sleep(.milliseconds(50)) }
            guard waiting != nil, status.questions == card, let question = status.question else { return }
            await sayMore(question.needsHand ? Self.needsAClick : Self.shallI)
        }
    }

    private func dropAction() {
        acts += 1
        acting?.cancel()
        acting = nil
        answer(.other)
        status.isWorking = false
    }

    private func caller(_ text: String, isUnfinished: Bool = false) -> (profile: Profile, request: String)? {
        for profile in profiles where profile.id == status.profile.id || habits.answering.contains(profile.id) {
            if let request = WakePhrase(profile).request(in: text, isUnfinished: isUnfinished) { return (profile, request) }
        }
        return nil
    }

    private func wakeIfCalled(_ text: String, isUnfinished: Bool = false) async -> Bool {
        guard habits.wakesByName, let caller = caller(text, isUnfinished: isUnfinished) else { return false }
        await use(caller.profile.id)
        await wake()
        return true
    }

    private func useCalledProfile(_ text: String) async {
        if let caller = caller(text) { await use(caller.profile.id) }
    }

    private func withoutWakePhrase(_ live: LiveText) -> LiveText {
        guard let request = caller(live.text, isUnfinished: true)?.request else { return live }
        return live.dropping(LiveText(final: live.text).settled.count - LiveText(final: request).settled.count)
    }

    private func wake() async {
        memoryTimer?.cancel()
        status.heard = LiveText()
        isWakeCertain = true
        readAhead()
        keepAwake()
        sessionLog.notice("Awake")
        await enter(.listening)
        lineBegan()
    }

    private func sleep(_ chime: Chime?, because reason: SleepReason) async {
        guard status.state != .asleep else { return }
        sessionLog.notice("Asleep: \(reason.rawValue, privacy: .public), was \(String(describing: self.status.state), privacy: .public)")
        sleepTimer?.cancel()
        dropAction()
        turnedDown = nil
        letGo()
        await endReply()
        status.heard = LiveText()
        await enter(.asleep)
        if let chime { send.yield(.chime(chime)) }
        memoryTimer?.cancel()
        memoryTimer = Task { [clock, waits] in
            try? await clock.sleep(waits.memory)
            if !Task.isCancelled { self.forget() }
        }
    }

    private func forget() {
        memory = Memory()
        lastDone = nil
        secretAsked = nil
        send.yield(.conversationEnded)
    }

    private func keepAwake(until deadline: ContinuousClock.Instant? = nil) {
        sleepTimer?.cancel()
        let sleepsAt = deadline ?? clock.now() + habits.awake
        self.sleepsAt = sleepsAt
        sleepTimer = Task {
            try? await clock.sleep(sleepsAt - clock.now())
            if !Task.isCancelled { await self.sleep(.timedOut, because: .timedOut) }
        }
    }

    private func rest(until deadline: ContinuousClock.Instant? = nil) async {
        guard reply == nil, waiting == nil, status.state != .asleep else { return }
        if !status.hears, held == nil { return await sleep(nil, because: .muted) }
        keepAwake(until: deadline)
        await enter(held == nil ? .listening : .paused, hasIgnored: deadline != nil)
    }

    private var isAtWork: Bool { reply != nil || acting != nil || waiting != nil || held != nil }

    public var isOnTask: Bool { watching != nil || glides == 0 && (reply?.isComplete == false || acting != nil || waiting != nil) }

    private func performing(isGlide: Bool, _ step: () async -> ActionOutcome) async -> ActionOutcome {
        glides += isGlide ? 1 : 0
        defer { glides -= isGlide ? 1 : 0 }
        return await step()
    }

    private var isTalking: Bool { reply.map { !$0.heard.isEmpty } == true && !isVoiceDone }

    private var mayStillHearHerself: Bool { isTalking || quietSince.map { clock.now() - $0 < .milliseconds(500) } ?? false }

    private var isBusy: Bool { [.thinking, .speaking].contains(status.state) || status.state == .acting && reply != nil }

    private func enter(_ state: State, hasIgnored: Bool = false) async {
        if state != status.state, [.listening, .paused].contains(state) {
            if hasIgnored { ignoredAt = clock.now() } else { tookTurn() }
        }
        status.state = state
        if state != .speaking { status.saying = "" }
        await ears.attend(state == .asleep ? .asleep : state == .speaking ? .speaking : .awake)
    }

    private func warmUp() {
        Task {
            own = await settings()
            let (instructions, tools) = (instructions, tools)
            if let last = warmed, last.instructions == instructions, last.tools == tools, clock.now() - last.at < .seconds(30) { return }
            warmed = (instructions, tools, clock.now())
            try? await brain.prepare(instructions: instructions, tools: tools)
        }
    }

    private func ask(_ text: String, isTyped: Bool, isAnswer: Bool, parting: SpokenControl? = nil, tried: String? = nil, from place: UserRequest.Place) async {
        var next = Work(request: UserRequest(text, from: place), limits: limits), isSameLine = false
        if let work, work.news.isEmpty, !isTyped, status.state == .thinking, reply?.heard.isEmpty == true, work.steps.isEmpty {
            isSameLine = true
            next.request = UserRequest(work.request.said + " " + text, from: work.request.place)
            next.request.isAlso(from: place)
            next.isSecret = work.isSecret
        } else if var work = work ?? held?.work, work.news.isEmpty, let addition = RequestKind.addition(text) ?? (Question.agrees(text) || self.work != nil && SafetyGate.ordersTheCover(text) ? text : nil) {
            work.request.add(addition, isExtra: true)
            work.request.isAlso(from: place)
            work.results.append("The user added something to the request.")
            (work.doneOnScreen, work.doneNow, work.told, work.avoided) = ([], [], [], [])
            next = work
        }
        next.isSecret = next.isSecret || isAnswer || Secret.isMentioned(in: next.request.said)
        next.isTyped = isTyped
        next.heard = isTyped ? "" : place == .phone ? Self.spokeOnThePhone : isNamed ? Self.saidHerName : began + Self.leftOutHerName + (isFaceUp ? Self.whileFaceToFace : "")
        (next.parting, next.tried) = (parting, tried)
        if let tried { next.results.append("You tried this at once, and it didn't work: \(tried)") }
        if let turnedDown {
            if turnedDown.said.isEmpty || isSameLine { next.results.append(Self.turnedDown(turnedDown.message)) }
            self.turnedDown = TurnedDown(message: turnedDown.message, said: isSameLine ? "\(turnedDown.said) \(text)" : text)
        }
        let isHidden = next.isSecret || Secret.hasCard(next.request.said) && !Secret.hasCard(text)
        let before = Before(work: work, held: held, glide: acting != nil && isGliding ? lastDone : nil, memory: memory, said: Moment(.you, isHidden ? Secret.notKept : text, detail: isTyped ? "Typed" : nil))
        dropAction()
        if let stopped = before.stopped, stopped.request.id != next.request.id {
            next.results.append(Self.stopped(in: stopped))
            letGo()
        }
        held = nil
        await endReply()
        await start(next, before: before)
    }

    private func start(_ work: Work, before: Before? = nil) async {
        sleepTimer?.cancel()
        lastDone = nil
        replies += 1
        let id = replies
        status.heard = LiveText(final: work.request.said)
        status.steps = work.steps
        reply = Reply(id: id, question: work.request.said, news: work.news, before: before)
        self.work = work
        self.work?.stoppedFor = ""
        if before == nil { self.work?.heard = "" }
        await enter(.thinking)
        guard id == replies else { return }
        asking = Task { await self.run(id) }
    }

    private func stopWatching() {
        watching?.cancel()
        watching = nil
    }

    private func watch() {
        stopWatching()
        watching = Task {
            defer { if !Task.isCancelled { watching = nil } }
            guard let answer = await hands.answer() else { return }
            while !Task.isCancelled, isHearing || isAtWork { try? await clock.sleep(.milliseconds(200)) }
            guard !Task.isCancelled else { return }
            if status.state == .asleep { await wake() }
            var work = Work(request: UserRequest(""), limits: limits)
            let text = answer.text.count > 6_000 ? "…" + answer.text.suffix(6_000) : answer.text
            work.news = ["\(answer.name) answered: \(Snapshot.quote(text, 6_001))"]
            work.results = work.news
            await start(work)
        }
    }

    private enum Next { case finished, again(isLookAsked: Bool), declined(String), ignored, resumed, problem(Notice), gone }

    private func run(_ id: Int) async {
        var isLookAsked = false
        while reply?.id == id {
            switch await round(id, isLookAsked: isLookAsked) {
            case .gone: return
            case .finished:
                await learnFromWork()
                return await finish(id)
            case .problem(let problem):
                status.notice = problem
                return await finish(id)
            case .ignored:
                guard work?.isTyped == false, let before = reply?.before else {
                    status.notice = Self.noAnswer
                    return await finish(id)
                }
                return await overlook(before)
            case .resumed: return await resume()
            case .declined(let words):
                if !status.steps.isEmpty { status.steps.removeLast() }
                await enter(.thinking)
                await say(words, id)
                return await finish(id)
            case .again(let asked):
                isLookAsked = asked
                guard let work, !work.limits.isReached else { return await giveBack() }
                if status.state != .speaking { await enter(.thinking) }
            }
        }
    }

    private func overlook(_ before: Before) async {
        let heard = reply.map { Snapshot.turn($0.question, on: $0.place, at: date()) }
        (reply, work, status.isWorking, status.heard) = (nil, nil, false, LiveText())
        (memory, held) = (before.memory, before.held)
        turnedDown?.said = ""
        send.yield(.happened(Moment(.overheard, before.said.text, at: before.said.at)))
        if let heard { memory.add(asked: heard, answered: Action.ignore.line) }
        if let glide = before.glide { return await act(glide, UserRequest(""), saying: "") }
        guard var paused = before.work else { return await rest(until: sleepsAt) }
        paused.results.append(Self.spokeToOthers)
        await start(paused)
    }

    private func resume() async {
        guard let reply, let before = reply.before, var work = before.stopped else { return }
        memory = before.memory
        work.request.add(reply.question)
        work.results.append(Self.saidWhileStopped)
        (work.doneOnScreen, work.doneNow, work.told, work.avoided) = ([], [], [], [])
        work.isSecret = work.isSecret || self.work?.isSecret == true
        await endReply(isOver: false)
        await start(work)
    }

    private func finish(_ id: Int) async {
        guard reply?.id == id else { return }
        status.isWorking = false
        reply?.isComplete = true
        if reply?.sentences.isEmpty == true || isVoiceDone { await completeReply() }
    }

    private func giveBack() async {
        guard let work else { return }
        let isFailing = work.limits.keepsFailing
        await setAside(work, because: Self.gaveBack)
        await announce(isFailing ? Self.keepsFailing(work.problem) : Self.tooLong)
    }

    private func round(_ id: Int, isLookAsked: Bool) async -> Next {
        guard var now = work else { return .gone }
        guard await mayAsk() else { return .problem(Self.limitReached) }
        if now.learned == nil { now.learned = await fitting(now.request.said) }
        let learned = now.rounds.isEmpty ? now.learned ?? "" : ""
        shown = nil
        let started = clock.now()
        waited = .zero
        if !now.rounds.isEmpty, let unsettled = await hands.settle() { now.results.append(unsettled) }
        own = await settings()
        let greeting = await greeting(for: now.request.said)
        guard reply?.id == id else { return .gone }
        let place = await hands.place()
        var screen = place + "\n" + Snapshot.unread, picture: Photograph?, failure: String?
        pictured = nil
        if isLookAsked || !now.rounds.isEmpty || RequestKind.needsScreen(now.request.said) || now.learned?.isEmpty == false {
            do {
                do { picture = try await hands.photograph(longEdge: brain.pictureEdge) } catch {
                    if isLookAsked {
                        guard !now.told.contains(.look) else {
                            work?.isFailing = true
                            await say(Self.notice(for: error).text, id)
                            return .finished
                        }
                        now.told.append(.look)
                        failure = Self.notice(for: error).text
                        now.results.append("look: no picture. \(Self.notice(for: error).text)")
                    }
                }
                pictured = picture.map { ($0.width, $0.height) }
                var seen = try await hands.look()
                seen.imageSize = picture.map { ($0.width, $0.height) }
                screen = seen.text
                shown = seen
            } catch let lost as AppLost {
                return reply?.id == id ? .problem(Notice(lost.text)) : .gone
            } catch {
                now.results.append("look: failed. \(Self.notice(for: error).text)")
                if let pictured { screen = place + "\n" + Snapshot.pictureOnly(pictured) } else { failure = Self.notice(for: error).text }
            }
        }
        guard reply?.id == id else { return .gone }
        if reply?.place.isEmpty == true { reply?.place = place }
        let read = shown.map { shown in
            var content = shown
            content.focused = nil
            return "\(content.text)\n\(content.count) \(content.textDigest)"
        } ?? ""
        let isSame = !read.isEmpty && read == now.screen
        if isSame, case .click(_, _, .left)? = now.doneNow.last { now.results.append(Self.nothingChanged) }
        now.doneOnScreen = isSame ? now.doneOnScreen + now.doneNow : []
        (now.screen, now.doneNow) = (read, [])
        now.leave(for: place)
        if picture == nil { now.left = nil }
        now.forgetPictures()

        let screenshot = picture.map { TurnInput.Screenshot(jpeg: $0.jpeg) }
        var input = TurnInput(
            instructions: instructions, history: memory.messages + now.rounds,
            text: Snapshot.turn(now.request.said, on: screen, results: now.results, at: date(), learned: learned, goal: await lessons?.goal?.written ?? "", you: you(from: now.request.place), heard: now.rounds.isEmpty ? now.heard : "", greeting: greeting), screenshot: screenshot,
            needsThinking: now.limits.needsThinking, tools: tools)
        input.isSeeing = shown != nil || pictured != nil
        func turn(on screen: String) -> String { Snapshot.turn(now.request.said, on: screen, results: now.results, at: date(), learned: learned) }
        let (asked, seen) = (turn(on: place), turn(on: shown == nil ? place : screen))
        now.results = []
        work = now

        saidBeforeRound = reply?.sentences.count ?? 0
        var reader = CommandStream(), lines: [String] = [], next: Next?, isLastSpeech = true
        var letters: Int?, isCounted = false
        defer { if let letters, !isCounted { send.yield(.used(Usage(brokenOff: input, after: letters))) } }
        do {
            answer: for try await event in brain.turn(input, patience: brain.firstWordWait ?? waits.firstWord, clock: clock) {
                if letters == nil { letters = 0 }
                if case .usage(let usage) = event {
                    isCounted = true
                    send.yield(.used(usage))
                }
                guard reply?.id == id else { return .gone }
                switch event {
                case .usage, .thinking: break
                case .refused(let refusal):
                    next = await handle(.refused(refusal), id, &lines, &isLastSpeech, &failure)
                    if next != nil { break answer }
                case .text(let text):
                    letters = (letters ?? 0) + text.utf8.count
                    for event in reader.add(text) {
                        next = await handle(event, id, &lines, &isLastSpeech, &failure)
                        if next != nil { break answer }
                    }
                }
            }
            if next == nil {
                for event in reader.finish() where next == nil { next = await handle(event, id, &lines, &isLastSpeech, &failure) }
            } else { await brain.interrupt() }
        } catch {
            guard reply?.id == id else { return .gone }
            if let tried = now.tried, case .notConnected? = error as? BrainError { return .problem(Notice(tried)) }
            return .problem(Self.notice(for: error))
        }
        guard reply?.id == id, !Task.isCancelled else { return .gone }
        if lines.isEmpty { return .problem(Self.noAnswer) }
        work?.forgetPictures()
        work?.lastSeen = seen
        work?.rounds += [.init(.user, asked, screenshot: screenshot), .init(.assistant, lines.joined(separator: "\n"))]
        work?.limits.ended(failure, took: clock.now() - started - waited)
        if let next { return next }
        if !isLastSpeech || work?.steps.count ?? 0 > now.steps.count { return .again(isLookAsked: false) }
        guard now.rounds.isEmpty, now.steps.isEmpty, !now.isNudged, !isOnlyCalled(now.request.said),
            RequestKind.needsScreen(now.request.said) || RequestKind.promises(reply?.sentences.joined(separator: " ") ?? "")
        else { return .finished }
        work?.isNudged = true
        work?.results.append(Self.onlySpoke)
        return .again(isLookAsked: false)
    }

    static let unchanged = "not done again. You did this already and the screen hasn't changed since, " + alreadyWorked
    static let nothingChanged = "That click landed, and no text on the screen changed. If a click was all that was asked, it is done. " + missed
    static let clickedBefore = "not done again. You clicked there already and the screen hasn't changed since. If that did what was asked, go on with the next step, or call done if there is none. " + missed
    private static let missed = "If it was meant to open or play something and didn't, it missed: find the thing by its words, then press its number."
    static let allowedBefore = "not done again. The user said yes to exactly this earlier in this task, and it was done then, " + alreadyWorked
        + " One yes counts once, so if they wanted it more than once, tell them it was done once and that they can ask again."
    static let aYesCountsOnce = "You said yes once, so I did it once. Ask me again to repeat it."
    static let nameless = "not done. It needs the user's yes, and nothing at that spot says its name, so they couldn't tell what they allow. "
        + "Get the link or control it belongs to with find, by the words beside it in the screenshot, and press its number. Only if find has none, click the same spot again, and the user is asked."
    static let carriesText = "not done. The address holds more than the user's own words, so it needs their yes. "
        + "Open the site's front page, or its search with only words the user said, and go on from there. Only if that can't do it, open the same address again, and the user is asked."
    static func doneBefore(_ why: String) -> String { "not done again. \(why), " + alreadyWorked }
    private static let alreadyWorked = "so it already worked. Go on with the next step, or call done if there is none."
    static let noAnswer: Notice = "I didn't get an answer. Please ask again."
    static let spokeToOthers = "You paused while the user spoke to someone else. Go on with the task."
    static let notStopped = "You haven't stopped in the middle of a task."
    static let notFinished = "then you stopped before it was finished"
    static let saidWhileStopped = "You had stopped. The last line under User said is what the user told you then. Go on with the task as they want it now."
    private static let tookOver = "The user took the mouse or keyboard, so you paused, and you wait for them to tell you to go on"
    private static let leaving = "The user said that they are leaving, so you paused to ask whether to cover the screen"
    private static let gaveBack = "It was taking too long or kept failing, so you stopped and asked the user whether to go on"
    static let whatToChange = "What should I change?"
    private static func left(_ question: Question, _ verdict: Verdict) -> String {
        let left = question.isMessage ? "I didn’t send it" : "I left it"
        return switch verdict {
        case .no where question.isMessage: "Okay, \(left). \(whatToChange)"
        case .silence: "I heard no answer, so \(left)."
        case .yes, .no, .other: "Okay, \(left)."
        }
    }
    private static func turnedDown(_ message: Question) -> String {
        "The user said no to \(Snapshot.quote(message.spoken, 400)). If they now say what to change, in its words or in who gets it, change only that, keep the rest of their words and send it: the app shows them the new message and asks, so never ask that yourself. "
            + "If they say something else about it, call ask with only \"\(whatToChange)\" when they want it sent and it isn't clear what to change. Don't offer the same message again unless they ask for exactly that one."
    }
    static let sameMessage = "not done. It is still the message the user said no to. If they told you what to change, change it in the box and send that. If they didn't, call ask with only \"\(whatToChange)\" and explain nothing."
    private static func asked(_ question: Question) -> String {
        "You asked the user \(Snapshot.quote(question.text, 400)), and what they say now is their answer. It isn't a plain yes, so that step isn't done"
    }
    private static func stopped(in work: Work) -> String {
        "\(work.stoppedFor). It was in the middle of the task before this one, \(Snapshot.quote(work.request.said, 1_000)), which isn't finished. "
            + "If what they say now is about that task, to go on with it in any words, change it, add to it or answer you, call resume. "
            + "If they want it left, say so in a few words. If they ask you for anything else, answer it or do it as usual, without going on with that task."
    }
    public static let notEnglish = "That was not said, because it isn't in English and your voice speaks only English. Say it in English, and go on from there. "
        + "Leave names, titles and words the user asked for in another language as they are, inside an English sentence."
    static func isASetting(_ setting: OwnSetting) -> String {
        "not saved yet. This sounds like your setting “\(setting.label)”, in the pane \(setting.pane.rawValue). If it is, change it there. If it isn't, call learn again."
    }
    static let onlySpoke = "You only spoke, and nothing was done. If the user asked you to do something, do it now with your tools, without repeating what you said. If they only wanted an answer, call done."

    private func unsaid(_ event: CommandStream.Event) -> String? {
        switch event {
        case .sentence(let words), .action(.ask(let words)): words
        case .action(.done(let words)): reply?.sentences.count == saidBeforeRound ? words : nil
        default: nil
        }
    }

    private func handle(_ event: CommandStream.Event, _ id: Int, _ lines: inout [String], _ isLastSpeech: inout Bool, _ failure: inout String?) async -> Next? {
        func note(_ line: String, _ result: String) { work?.results.append(Snapshot.result(of: line, result)) }
        let event = event == .sentence(Action.ignore.line) ? .action(.ignore) : event
        if event != .action(.ignore) { wasHers() }
        if let work, !work.isToldEnglish, let words = unsaid(event), Words.isForeign(words, inReplyTo: work.request.said) {
            self.work?.isToldEnglish = true
            lines.append(Action.say(words).line)
            self.work?.results.append(Self.notEnglish)
            return .again(isLookAsked: false)
        }
        switch event {
        case .sentence(let sentence):
            reply?.hasSpoken = true
            await say(sentence, id)
            return nil
        case .refused(let refusal):
            lines.append(refusal.line)
            note(refusal.line, "not understood, \(refusal.reason)")
            failure = refusal.reason
            return .again(isLookAsked: false)
        case .action(let action):
            lines.append(action.line)
            if case .say = action { isLastSpeech = true; return nil }
            isLastSpeech = false
            if work?.news.isEmpty == false, action.isSpoken == false { return .finished }
            switch action {
            case .ask(let question):
                work?.isAsking = true
                await say(question, id)
                return .finished
            case .done(let summary):
                if reply?.sentences.count == saidBeforeRound { await say(closing(summary), id) }
                return .finished
            case .resume:
                guard reply?.before?.stopped == nil else { return .resumed }
                note(action.line, "failed. \(Self.notStopped)")
                failure = Self.notStopped
                return .again(isLookAsked: false)
            case .ignore: return work?.rounds.isEmpty == true && work?.steps.isEmpty == true && reply?.sentences.isEmpty == true ? .ignored : .finished
            case .look: return .again(isLookAsked: true)
            case .history(let from, let to, let search):
                note(action.line, await lookUp(from, to, search))
                return .again(isLookAsked: false)
            case .until(let time):
                note(action.line, LocalTime.until(time, now: date()) ?? "not a time")
                return .again(isLookAsked: false)
            case .face(let wish):
                let problem = await carryOut(wish)
                guard reply?.id == id else { return .gone }
                note(action.line, problem.map { "failed. \($0)" } ?? "done")
                failure = problem
                return problem == nil ? nil : .again(isLookAsked: false)
            case .goal(let goal, let left):
                guard let lessons = mayKeep("\(goal) \(left)", action.line) else { return nil }
                await lessons.keep(goal: goal, left: left)
                note(action.line, left.isEmpty ? "finished" : "kept")
                return nil
            case .learn(let when, let how):
                if let work, !work.isToldSetting, let setting = own.first(where: { RequestKind.mentions($0.label, in: work.request.said) }) {
                    self.work?.isToldSetting = true
                    note(action.line, Self.isASetting(setting))
                    return .again(isLookAsked: false)
                }
                guard let lessons = mayKeep("\(when) \(how)", action.line) else { return nil }
                await lessons.teach(when: when, how: how)
                happened(.did, action.did(on: nil), detail: how)
                note(action.line, "saved")
                return nil
            default: break
            }
            if action.control != nil && shown == nil || action.isByPosition && pictured == nil {
                let problem = action.isByPosition ? "There was no screenshot to take that position from." : "You hadn't seen the controls yet."
                note(action.line, "failed. \(problem)")
                failure = problem
                return .again(isLookAsked: action.isByPosition)
            }
            if work?.doneNow.contains(where: \.mayChangeScreen) == false, work?.doneOnScreen.contains(where: { action.repeats($0, on: shown) }) == true {
                if work?.told.contains(where: { action.repeats($0, on: shown) }) == true {
                    if reply?.sentences.count == saidBeforeRound { await say(closing(Self.doneAlready), id) }
                    return .finished
                }
                let why = if case .click(_, _, .left) = action { Self.clickedBefore } else { Self.unchanged }
                work?.told.append(action)
                note(action.line, why)
                failure = why
                return .again(isLookAsked: false)
            }
            let (doing, done) = (action.doing(on: shown), action.did(on: shown))
            (status.doing, status.isWorking) = (doing, true)
            status.steps.append(doing)
            let step = work?.steps.count ?? 0
            work?.steps.append(doing)
            if status.state != .speaking { await enter(.acting) }
            guard let request = work?.request else { return .gone }
            if action.acts { lastDone = action.glide.map(InstantCommand.glide) }
            let began = clock.now(), ending = await settle(performing(isGlide: action.glide != nil) { await hands.perform(action, for: request) }) { await avoid($0, action, on: shown) }
            if action.glide != nil { waited += clock.now() - began }
            record(ending, done)
            guard reply?.id == id else { return .gone }
            work?.endings[step] = Self.ended(doing, ending)
            switch ending {
            case .done, .landed, .text:
                work?.isFailing = false
                work?.did.append(done)
                work?.doneNow.append(action)
                if action.acts { work?.hasActed = true }
                if case .write(_, _, true) = action { watch() }
            case .problem(let problem, _), .lost(let problem):
                work?.isFailing = true
                work?.problem = problem
            case .declined, .allowedBefore, .doneBefore, .stopped, .avoidable: break
            }
            switch ending {
            case .done: note(action.line, "done")
            case .landed(let place): note(action.line, "done, \(place)")
            case .text(let text):
                note(action.line, Snapshot.quote(text, 8_000))
                return .again(isLookAsked: false)
            case .problem(let problem, let hint):
                note(action.line, "failed. \(problem)" + (hint.isEmpty ? "" : " " + hint))
                failure = problem
                return .again(isLookAsked: false)
            case .allowedBefore(let question):
                if work?.toldOnce.contains(question) == true {
                    if reply?.sentences.count == saidBeforeRound { await say(Self.aYesCountsOnce, id) }
                    return .finished
                }
                work?.toldOnce.insert(question)
                note(action.line, Self.allowedBefore)
                failure = Self.allowedBefore
                return .again(isLookAsked: false)
            case .doneBefore(let why):
                if work?.told.contains(where: { action.repeats($0, on: shown) }) == true {
                    if reply?.sentences.count == saidBeforeRound { await say(closing(Self.doneAlready), id) }
                    return .finished
                }
                work?.told.append(action)
                note(action.line, Self.doneBefore(why))
                failure = Self.doneBefore(why)
                return .again(isLookAsked: false)
            case .stopped:
                note(action.line, "failed. \(Self.cutOff)")
                failure = Self.cutOff
                return .again(isLookAsked: false)
            case .avoidable(let why):
                note(action.line, why)
                failure = Snapshot.result(of: action.line, why)
                return .again(isLookAsked: false)
            case .lost(let lost): return .problem(Notice(lost))
            case .declined(let words): return .declined(words)
            }
            return nil
        }
    }

    private func avoid(_ question: Question, _ action: Action, on screen: Snapshot?) async -> Ending? {
        if let ending = await avoidTheSameMessage(question) { return ending }
        guard let why = question.isNameless ? Self.nameless : question.carriesText ? Self.carriesText : nil else { return nil }
        let isInsisting = work?.avoided.contains { action.repeats($0.action, on: screen) || question.carriesText && question == $0.question } == true
        guard !isInsisting else { return nil }
        work?.avoided.append((action, question))
        return .avoidable(why)
    }

    private func avoidTheSameMessage(_ question: Question) async -> Ending? {
        guard let turnedDown, question.isSameMessage(as: turnedDown.message), !question.isAskedForAgain(by: turnedDown.said) else { return nil }
        if let known = turnedDown.meaning { return known == .more ? nil : .declined(Self.whatToChange) }
        let meaning = await reading(of: turnedDown.said, to: question)
        guard ![.yes, .maybe].contains(meaning) else { return nil }
        self.turnedDown?.meaning = meaning
        return .avoidable(Self.sameMessage)
    }

    private func closing(_ words: String) -> String {
        guard let work, !work.hasActed, let problem = work.problem, !RequestKind.onlyAsks(work.request.said) else { return words }
        return "I couldn't do it. \(problem)"
    }

    private static func ended(_ doing: String, _ ending: Ending) -> String? {
        switch ending {
        case .done, .landed, .text: doing
        case .problem(let problem, _), .lost(let problem): "\(doing) (failed: \(problem))"
        case .declined: refused(doing)
        case .stopped: nil
        case .allowedBefore, .doneBefore: "\(doing) (not done again: it was done earlier)"
        case .avoidable: "\(doing) (not done: there may be a way that needs no question)"
        }
    }

    private static func refused(_ doing: String) -> String { "\(doing) (not done: the user didn't say yes)" }

    static let shownMoments = 60

    private func mayKeep(_ text: String, _ line: String) -> Lessons? {
        let problem = lessons == nil ? "Nothing can be kept here." : work?.isSecret == true || Secret.isPrivate(text) ? "Passwords and codes are never kept." : nil
        if let problem { work?.results.append(Snapshot.result(of: line, "failed. \(problem)")) }
        return problem == nil ? lessons : nil
    }

    private func fitting(_ said: String) async -> String {
        guard let lessons, !said.isEmpty else { return "" }
        return Lessons.written(await lessons.fitting(said))
    }

    private func learnFromWork() async {
        guard habits.learns, let lessons, let work, !work.request.said.isEmpty, !work.did.isEmpty, !work.isFailing, !work.isAsking,
            !work.isSecret, !Secret.hasCard(work.request.said)
        else { return }
        await lessons.learn(from: work.request.said, steps: work.did)
    }

    private func lookUp(_ from: String, _ to: String, _ search: String) async -> String {
        guard let history, let span = LocalTime.span(from: from, to: to) else { return "failed. No history is kept." }
        let found = await history.moments(in: span, matching: search)
        guard !found.isEmpty else { return search.isEmpty ? "nothing in that time" : "nothing found. Try fewer words, or none, or a wider time" }
        let shown = found.suffix(Self.shownMoments)
        let more = found.count > shown.count ? "the last \(shown.count) of \(found.count). Narrow the time or add words for the rest.\n" : "\n"
        return more + Recall.transcript(Array(shown), as: status.profile.name)
    }

    private func say(_ sentence: String, _ id: Int) async {
        guard reply?.id == id else { return }
        reply?.sentences.append(sentence)
        given += 1
        isVoiceDone = false
        await voice.say(sentence, as: status.profile.voice)
    }

    private func announce(_ sentence: String) async {
        replies += 1
        reply = Reply(id: replies, question: "")
        reply?.isComplete = true
        await say(sentence, replies)
    }

    public static let tooLong = "This is taking a while. Shall I go on?"
    static let pausedForYou = "Paused, you're using the Mac."
    static func keepsFailing(_ problem: String?) -> String { "That keeps failing. " + (problem.map { $0 + " " } ?? "") + "Shall I go on?" }
    static let doneAlready = "Done."
    public static let limitReached = Notice("Today’s token limit is reached. Instant commands still work.", .raiseLimit)

    public static func notice(for error: any Error, now: Date = .now) -> Notice {
        if let problem = error as? Problem { return Notice(problem.text) }
        return switch error as? BrainError ?? .unavailable {
        case .offline: "No internet. Instant commands still work."
        case .notConnected: Notice("No AI is connected yet. Instant commands still work.", .connect)
        case .keyRejected: Notice("Your AI didn’t accept the key.", .changeKey)
        case .noCredit: Notice("Your AI account has no credit left.", .addCredit)
        case .limitReached(let seconds): Notice("Your AI account’s limit is reached.\(seconds.map { " " + Self.again(in: $0, now) } ?? "")", .aiSettings)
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

    public func voice(_ event: VoiceEvent) async {
        switch event {
        case .failed(let problem):
            reply?.isUnheard = true
            failed(Notice("My voice failed: \(problem)"))
        case .began(let sentence):
            guard reply != nil else { return }
            if let next = questionsAloud.first, next.sentence == sentence {
                questionsAloud.removeFirst()
                guard waiting != nil, next.number == status.questions else { return await voice.skip() }
                readingQuestion = next.number
            } else {
                readingQuestion = nil
            }
            restartWait(whileReading: true)
            if isHeld, status.state != .speaking { ready = sentence } else { await begin(sentence) }
        case .finished(let count):
            guard reply != nil, count == given else { return }
            (isVoiceDone, quietSince, questionsAloud, readingQuestion) = (true, clock.now(), [], nil)
            hasAsked = reply?.spoken.hasSuffix("?") == true
            tookTurn()
            restartWait(whileReading: false)
            if reply?.isComplete == true { await completeReply() } else if status.state == .speaking { await enter(status.isWorking ? .acting : .thinking) }
        }
    }

    private func begin(_ sentence: String) async {
        reply?.heard.append(sentence)
        if let asked = Secret.asks(sentence) { secretAsked = (max(asked, secretAsked?.asked ?? asked), Self.answerLines) }
        isOverheard = true
        status.heard = LiveText()
        if status.state != .speaking, waiting == nil { await enter(.speaking) }
        if waiting == nil { status.saying = sentence }
    }

    private func hold(_ on: Bool) async {
        isHeld = on
        if !on, let sentence = ready {
            ready = nil
            await begin(sentence)
        }
        await voice.hold(on)
    }

    private func completeReply() async {
        wasHers()
        lastSpoken = reply?.spoken ?? ""
        remember()
        let parting = work?.steps.isEmpty == true && !hasAsked ? work?.parting : nil
        (reply, work, status.isWorking) = (nil, nil, false)
        if isHeld { await hold(false) }
        await follow(parting)
    }

    private func endReply(isOver: Bool = true) async {
        replies += 1
        guard reply != nil else { return }
        asking?.cancel()
        wasHers()
        lastSpoken = reply?.spoken ?? ""
        if isOver { remember() }
        if isTalking { quietSince = clock.now() }
        (reply, work, ready, isHeld, isVoiceDone, questionsAloud, readingQuestion) = (nil, nil, nil, false, true, [], nil)
        status.isWorking = false
        answer(.other)
        await brain.interrupt()
        await voice.stop()
    }

    private func remember() {
        guard let reply, !reply.question.isEmpty || !reply.news.isEmpty else { return }
        var lines: [String] = []
        if let steps = work?.ended, !steps.isEmpty { lines.append("done \(Snapshot.quote(steps.joined(separator: ", "), 8_000))") }
        if !reply.given.isEmpty { lines.append("say \(Snapshot.quote(reply.given, 4_000))") }
        guard !lines.isEmpty else { return }
        if !reply.given.isEmpty {
            happened(.reply, reply.given)
            spokeAt = date()
        }
        memory.add(asked: Snapshot.turn(reply.question, on: reply.place, results: reply.news, at: date()), answered: lines.joined(separator: "\n"))
    }
}

public struct Memory: Sendable {
    public static let characters = 160_000
    public private(set) var messages: [TurnInput.Message] = []

    public init() {}

    public mutating func add(asked: String, answered: String, replacingTheSame: Bool = false) {
        if replacingTheSame, messages.last?.text == answered { messages.removeLast(2) }
        messages += [.init(.user, asked), .init(.assistant, answered)]
        var size = messages.reduce(0) { $0 + $1.text.count }
        while size > Self.characters, messages.count > 2 {
            size -= messages[0].text.count + messages[1].text.count
            messages.removeFirst(2)
        }
    }
}
