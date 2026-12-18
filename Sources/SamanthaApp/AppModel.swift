import AppKit
import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaSession
import SamanthaSpeech
import Synchronization
import os

let log = Logger.samantha("app")

@MainActor
@Observable
public final class AppModel {
    enum Problem: Equatable {
        case microphoneRefused, noMicrophone, noAccessibility, noScreenRecording, shortcutTaken
        case downloadStopped, downloadDamaged, diskFull(gigabytes: Int), notStarted

        var stopsHer: Bool {
            switch self {
            case .downloadStopped, .downloadDamaged, .diskFull, .notStarted: true
            case .microphoneRefused, .noMicrophone, .noAccessibility, .noScreenRecording, .shortcutTaken: false
            }
        }
    }

    private struct Parts {
        let session: Session
        let listener: Listener
        let speaker: Speaker
        let voice: VoiceHelper?
        let computer: Computer
    }

    private final class Known: Sendable {
        let profiles: Mutex<[Profile]>
        init(_ profiles: [Profile]) { self.profiles = Mutex(profiles) }
    }

    final class Meter: Sendable {
        private let value = Mutex(0.0)
        var level: Double { value.withLock { $0 } }
        func add(_ level: Double) { value.withLock { $0 = max(level, $0 * 0.85) } }
    }

    private(set) var store: ProfileStore
    var profiles: [Profile] { store.profiles }
    @ObservationIgnored private let known: Known
    private(set) var status: Session.Status
    var problem: Problem?
    private(set) var isTyping = false
    var download: ModelStore.Progress?
    private var brief: Pill?
    private var isSlow = false
    var trial: WakeTrial?
    var isReady: Bool { parts != nil }
    var canHear: Bool { AudioEngine.isMicrophoneAllowed && problem != .noMicrophone }
    var isSettingUp = false

    @ObservationIgnored let meter = Meter()
    @ObservationIgnored private let audio = AudioEngine()
    private var parts: Parts?
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var microphoneName: String?
    @ObservationIgnored private var isMicrophoneStale = false
    @ObservationIgnored private var isUpdatingMicrophone = false
    private(set) var isMicrophoneOn = false
    private(set) var isMuted = UserDefaults.standard.bool(forKey: "muted")
    @ObservationIgnored private var isCalled = false
    @ObservationIgnored private var wasRefused = false
    @ObservationIgnored private var briefTimer: Task<Void, Never>?
    @ObservationIgnored private var slowTimer: Task<Void, Never>?
    @ObservationIgnored private let overlay = OverlayWindow()
    @ObservationIgnored private var monitor: InputMonitor?
    let spent = Spent()
    let ai = AISettings()
    let preferences = Preferences()
    let updates = Updates()
    let history = History(folder: OwnData.history)
    let recall = Recall(file: OwnData.memories)
    let lessons = Lessons(file: OwnData.lessons)
    private(set) var pastChanged = 0
    @ObservationIgnored var openSettings: (SettingsPane?) -> Void = { _ in }
    @ObservationIgnored var openSetup: () -> Void = {}
    @ObservationIgnored var openHistory: (HistoryTab) -> Void = { _ in }
    @ObservationIgnored private var keys: Shortcut?

    public init(_ store: ProfileStore) {
        self.store = store
        known = Known(store.profiles)
        let saved = UserDefaults.standard.string(forKey: "profile") ?? ProfileStore.standard
        status = Session.Status(profile: store[saved] ?? store.profiles[0])
    }

    private var wantsMicrophone: Bool { !isMuted && (preferences.values.wakesByName || isCalled || trial != nil) }

    func start() {
        Task { await prepare() }
        Task { for await change in audio.changes { await changed(change) } }
        let keys = Shortcut(act: { [weak self] in self?.shortcut($0) }, hold: { [weak self] in self?.shortcutIsDown($0) })
        self.keys = keys
        if !keys.use(preferences.values.shortcut) { problem = .shortcutTaken }
        preferences.changed = { [weak self] in self?.preferencesChanged(from: $0) }
        Task { [weak self] in
            while true {
                self?.updates.checkDaily()
                try? await Task.sleep(for: .seconds(3_600))
            }
        }
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(2))
                await self?.recheckPermissions()
            }
        }
    }

    private func recheckPermissions() async {
        switch problem {
        case .noAccessibility where Computer.isAllowed, .noScreenRecording where ScreenCapture.isAllowed: problem = nil
        default: break
        }
        guard wasRefused, parts != nil, AudioEngine.isMicrophoneAllowed else { return }
        wasRefused = false
        await updateMicrophone()
    }

    private func preferencesChanged(from old: Preferences.Values) {
        let new = preferences.values
        if new.shortcut != old.shortcut {
            if keys?.use(new.shortcut) == false { problem = .shortcutTaken } else if problem == .shortcutTaken { problem = nil }
            monitor?.hers = new.shortcut.press
        }
        guard let parts else { return }
        let habits = preferences.habits(profiles)
        if new.historyDays != old.historyDays { Task { await keepHistory() } }
        if new.remembers != old.remembers { Task { await useMemories() } }
        Task {
            await parts.session.use(habits)
            await parts.computer.use(new.rules)
            if new.wakesByName != old.wakesByName { await updateMicrophone() }
        }
    }

    private func prepare(deep: Bool = false) async {
        guard parts == nil, !isPreparing else { return }
        isPreparing = true
        defer { isPreparing = false }
        if problem?.stopsHer == true { problem = nil }
        var isFirstTime = false
        do {
            let (steps, send) = AsyncStream.makeStream(of: ModelStore.Progress.self, bufferingPolicy: .bufferingNewest(1))
            let loading = Task.detached {
                defer { send.finish() }
                try await ModelStore.download(deep: deep) { send.yield($0) }
            }
            for await step in steps {
                (isFirstTime, download) = (true, step)
                try? await Task.sleep(for: .milliseconds(100))
            }
            download = nil
            try await loading.value
        } catch {
            return problem = switch error {
            case ModelStore.Failure.diskFull(let bytes): .diskFull(gigabytes: Int((Double(bytes) / 1e9).rounded(.up)))
            case ModelStore.Failure.corrupt: .downloadDamaged
            default: .downloadStopped
            }
        }
        if isFirstTime { show(Pill(.thinking, "Getting ready", detail: "The first time takes a few minutes"), for: nil) }
        do {
            try await load()
        } catch {
            hideBrief()
            return problem = .notStarted
        }
        hideBrief()
        await updateMicrophone()
        if !isSettingUp { greet() }
        if parts?.voice == nil {
            log.error("The voice didn’t load")
            show(Pill(.problem, "My voice didn’t load, so I’m using the Mac’s voice for now."), for: .seconds(10))
        }
    }

    private func load() async throws {
        let profiles = profiles, known = known
        async let ears = Listener.load { text in Session.isComplete(text, profiles: known.profiles.withLock { $0 }) }
        async let helper = try? VoiceHelper.start(voices: Set(profiles.map(\.voice)))
        let listener = try await ears
        let voice = await helper, speaker = Speaker(output: audio, voice: voice)
        let computer = Computer(draw: { [weak self] marks in await self?.show(marks) })
        await computer.use(preferences.values.rules)
        let session = Session(
            profiles: profiles, active: status.profile, habits: preferences.habits(profiles), brain: ai.brain, voice: speaker, ears: listener,
            hands: GuardedHands(computer: computer, mayAct: { [weak self] in await self?.mayAct() == true }, maySee: { [weak self] in await self?.maySee() == true }),
            history: history, lessons: lessons, mayAsk: { [weak self] in await self?.spent.isLimitReached != true })
        parts = Parts(session: session, listener: listener, speaker: speaker, voice: voice, computer: computer)
        ai.changed = { Task { await session.changedAI() } }
        monitor = InputMonitor { event in
            Task {
                switch event {
                case .stop: await session.stop()
                case .takeover: await session.userTookOver()
                }
            }
        }
        monitor?.hers = preferences.values.shortcut.press

        await useMemories()
        Task { await keepHistory() }
        Task { await settle() }
        Task { for await update in session.updates { await received(update) } }
        Task.detached { [weak self] in
            for await event in listener.events where await self?.isTrying(event) != true {
                switch event {
                case .started: log.info("Hearing speech")
                case .finished(let text, _): log.info("Heard \(text, privacy: .private)")
                case .nothing: log.info("Heard nothing")
                case .partial, .paused: break
                }
                await session.heard(event)
            }
        }
        Task.detached { for await event in speaker.events { await session.voice(event) } }
        Task.detached(priority: .high) { [audio, meter] in
            for await frame in audio.frames {
                meter.add(Double(frame.level))
                try? await listener.hear(frame)
            }
        }
    }

    private func show(_ marks: [Computer.Mark]) { overlay.show(marks, status.profile) }

    private func mayAct() -> Bool {
        if Computer.isAllowed {
            if problem == .noAccessibility { problem = nil }
            return true
        }
        Computer.askForPermission()
        problem = .noAccessibility
        return false
    }

    private func maySee() -> Bool {
        if ScreenCapture.isAllowed {
            if problem == .noScreenRecording { problem = nil }
            return true
        }
        problem = .noScreenRecording
        return false
    }

    private func received(_ update: Session.Update) async {
        switch update {
        case .chime(let chime): if preferences.values.hasChimes { NSSound(named: chime.sound)?.play() }
        case .used(let usage): spent.add(usage)
        case .happened(let moment):
            if preferences.values.historyDays > 0 { try? await history.add(moment) }
            if preferences.values.remembers { await recall.add(moment) }
            pastChanged += 1
        case .conversationEnded: Task { await settle() }
        case .status(let new):
            let old = status
            status = new
            if new.state != old.state { log.notice("Now \(String(describing: new.state), privacy: .public)") }
            if new.profile != old.profile { UserDefaults.standard.set(new.profile.id, forKey: "profile") }
            if new.state == .asleep, old.state != .asleep, isCalled {
                isCalled = false
                if !preferences.values.wakesByName { Task { await updateMicrophone() } }
            }
            monitor?.isWorking = new.isWorking && new.state != .needsYou && Computer.isAllowed
            monitor?.isBusy = [.thinking, .acting, .speaking].contains(new.state) && Computer.isAllowed
            guard new.state != old.state else { return }
            slowTimer?.cancel()
            isSlow = false
            if new.state == .thinking {
                slowTimer = Task {
                    try? await Task.sleep(for: .seconds(8))
                    if !Task.isCancelled { isSlow = true }
                }
            }
        }
    }

    func settle() async {
        guard preferences.values.remembers, await recall.hasWaiting, !spent.isLimitReached, let brain = ai.quickBrain else { return }
        do {
            for usage in try await recall.settle(with: brain, as: status.profile.name) { spent.add(usage) }
        } catch {
            log.error("Memory not kept: \(String(describing: error), privacy: .public)")
        }
        await useMemories()
    }

    func forget(_ note: MemoryNote.ID?) async {
        if let note { await recall.forget(note) } else { await recall.forgetAll() }
        await useMemories()
    }

    func teach(_ lesson: Lesson.ID?, when: String, how: String) async {
        if let lesson { await lessons.change(lesson, when: when, how: how) } else { await lessons.teach(when: when, how: how) }
        pastChanged += 1
    }

    func forget(lesson: Lesson.ID?) async {
        if let lesson { await lessons.forget(lesson) } else { await lessons.forgetAll() }
        pastChanged += 1
    }

    func troubles() async -> [History.Trouble] {
        let now = Date.now
        return await history.troubles(in: now.addingTimeInterval(-7 * 86_400)..<now.addingTimeInterval(60))
    }

    func clearHistory() async throws {
        defer { pastChanged += 1 }
        try await history.clear()
    }

    private func keepHistory() async {
        await history.keep(days: preferences.values.historyDays)
        pastChanged += 1
    }

    private func useMemories() async {
        await parts?.session.remember(preferences.values.remembers ? recall.remembered : "")
        pastChanged += 1
    }

    func greet() {
        guard let parts, !UserDefaults.standard.bool(forKey: "greeted") else { return }
        UserDefaults.standard.set(true, forKey: "greeted")
        let keys = preferences.values.shortcut.name, phrase = status.profile.wakePhrase
        let how = preferences.values.wakesByName && isMicrophoneOn ? "Say “\(phrase)”, or press \(keys)" : "Press \(keys)"
        show(Pill(.speaking, "Ready. \(how).", detail: "I’m in the menu bar"), for: .seconds(12))
        let spoken = preferences.values.wakesByName && isMicrophoneOn ? "Say \(phrase) whenever you need me, and \(status.profile.goodbye) when you’re done." : "Press \(keys) whenever you need me."
        Task { await parts.session.tryVoice("Hi, I’m \(status.profile.name). \(spoken)", status.profile.voice) }
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        UserDefaults.standard.set(muted, forKey: "muted")
        Task {
            await updateMicrophone()
            if muted { show(Pill(.muted, "Microphone off", button: .unmute), for: .seconds(3)) } else { hideBrief() }
        }
    }

    private func updateMicrophone() async {
        guard let parts else { return }
        isMicrophoneStale = true
        guard !isUpdatingMicrophone else { return }
        isUpdatingMicrophone = true
        defer { isUpdatingMicrophone = false }
        while isMicrophoneStale {
            isMicrophoneStale = false
            if problem == .microphoneRefused || problem == .noMicrophone { problem = nil }
            try? await parts.listener.reset()
            var isOn = false
            if wantsMicrophone, !AudioEngine.isMicrophoneAllowed { try? await audio.start(listening: false) }
            if wantsMicrophone {
                if await !AudioEngine.askForMicrophone() { (problem, wasRefused) = (.microphoneRefused, true) } else if wantsMicrophone {
                    do {
                        try await audio.start(listening: true)
                        (isOn, microphoneName) = (true, AudioEngine.microphoneName)
                    } catch {
                        log.error("Microphone didn’t start: \(String(describing: error), privacy: .public)")
                        problem = .noMicrophone
                    }
                }
            }
            do {
                if !isOn { try await audio.start(listening: false) }
                await parts.speaker.playAgain()
            } catch { await parts.session.stop() }
            isMicrophoneOn = isOn
            let echo = await audio.cancelsEcho ? "echo cancelled" : "echo not cancelled"
            log.notice("Microphone \(isOn ? "on" : "off", privacy: .public), \(AudioEngine.microphoneName ?? "none", privacy: .public), \(echo, privacy: .public), problem \(String(describing: self.problem), privacy: .public)")
            await parts.session.setMuted(!isOn)
        }
    }

    private func changed(_ change: AudioEngine.Change) async {
        switch change {
        case .restarted(let name):
            if wantsMicrophone, !isMicrophoneOn, AudioEngine.isMicrophoneAllowed { return await updateMicrophone() }
            await parts?.speaker.playAgain()
            if let name, let old = microphoneName, name != old, status.state != .asleep { show(Pill(.listening, "Switched to \(name)"), for: .seconds(3)) }
            microphoneName = name ?? microphoneName
        case .failed: await updateMicrophone()
        }
    }

    func shortcut(_ meaning: ShortcutGesture.Meaning) {
        guard let session = parts?.session else {
            if isPreparing, download == nil { show(Pill(.thinking, "Getting ready"), for: .seconds(3)) }
            return
        }
        switch meaning {
        case .talk: talk()
        case .finish: if isMicrophoneOn { Task { await session.finishTalking() } }
        case .type: (brief, isTyping) = (nil, true)
        }
    }

    func shortcutIsDown(_ isDown: Bool) {
        if let listener = parts?.listener { Task { await listener.keepOpen(isDown) } }
    }

    func talk() {
        guard let session = parts?.session else { return shortcut(.talk) }
        isCalled = true
        Task {
            if wantsMicrophone, !isMicrophoneOn || !AudioEngine.isMicrophoneAllowed { await updateMicrophone() }
            if !isMicrophoneOn {
                await session.stop()
                if problem == nil { show(Pill(.muted, "Microphone off", button: .unmute), for: .seconds(3)) }
            } else {
                await session.listen()
            }
        }
    }

    func type(_ text: String?) {
        isTyping = false
        guard let text, let session = parts?.session else { return }
        problem = nil
        Task { await session.typed(text) }
    }

    func answer(_ yes: Bool, to question: Int) {
        if let session = parts?.session { Task { await session.answer(yes, to: question) } }
    }

    func use(_ id: String) {
        if let session = parts?.session { Task { await session.use(id) } } else if let profile = profiles.first(where: { $0.id == id }) {
            status.profile = profile
            UserDefaults.standard.set(id, forKey: "profile")
        }
    }

    func save(_ profile: Profile) throws {
        try store.save(profile)
        profilesChanged()
    }

    func delete(_ id: String) throws {
        try store.delete(id)
        profilesChanged()
    }

    func add(_ file: URL) throws -> Profile {
        let added = try store.add(Data(contentsOf: file))
        profilesChanged()
        return added
    }

    private func profilesChanged() {
        let profiles = profiles
        known.profiles.withLock { $0 = profiles }
        guard let parts else {
            status.profile = store[status.profile.id] ?? profiles[0]
            return
        }
        let habits = preferences.habits(profiles), voices = Set(profiles.map(\.voice))
        Task {
            await parts.session.setProfiles(profiles)
            await parts.session.use(habits)
        }
        if let helper = parts.voice { Task.detached(priority: .utility) { for voice in voices { try? await helper.prepare(voice) } } }
    }

    func tryVoice(_ voice: String, as name: String) async -> Bool {
        guard let parts, let helper = parts.voice else { return false }
        do { try await helper.prepare(voice) } catch { return false }
        await parts.session.tryVoice("Hello, I’m \(name). This is how I sound.", voice)
        return true
    }

    func tryPhrase(_ phrase: String?) {
        let wasOn = trial != nil
        trial = phrase.map { WakeTrial($0) }
        guard wasOn != (trial != nil), let parts else { return }
        Task {
            if trial != nil { await parts.session.sleep() }
            if wantsMicrophone != isMicrophoneOn { await updateMicrophone() }
        }
    }

    private func isTrying(_ event: HearingEvent) -> Bool {
        guard trial != nil else { return false }
        if case .finished(let text, _) = event { trial?.hear(text) }
        return true
    }

    func deleteEverything() async throws {
        await parts?.session.stop()
        await audio.stop()
        do {
            try await OwnData.deleteAll()
        } catch {
            await updateMicrophone()
            throw error
        }
        NSApp.terminate(nil)
    }

    func screenLocked() {
        type(nil)
        sleep()
    }

    func sleep() {
        if let session = parts?.session { Task { await session.sleep() } }
    }

    func press(_ button: Pill.Button) {
        let session = parts?.session
        switch button {
        case .stop: Task { await session?.stop() }
        case .skip: Task { await session?.skip() }
        case .carryOn: Task { await session?.carryOn() }
        case .raiseLimit:
            spent.raiseLimit()
            Task { await session?.dismiss() }
            show(Pill(.speaking, "Today’s limit is now \(spent.todaysLimit.formatted()) tokens. Ask me again."), for: .seconds(5))
        case .addCredit:
            Task { await session?.dismiss() }
            if let provider = ai.connection?.provider { NSWorkspace.shared.open(provider.billingPage) } else { openSettings(.ai) }
        case .connect, .changeKey, .aiSettings:
            Task { await session?.dismiss() }
            if button == .changeKey, let provider = ai.connection?.provider { ai.edit(provider) }
            openSettings(.ai)
        case .dismiss: if problem != nil { problem = nil } else { Task { await session?.dismiss() } }
        case .unmute: setMuted(false)
        case .otherShortcut: openSettings(.general)
        case .retry:
            let deep = problem == .downloadDamaged || problem == .notStarted
            Task { await prepare(deep: deep) }
        case .openSettings:
            let permission: Permission = switch problem {
            case .noAccessibility: .accessibility
            case .noScreenRecording: .screenRecording
            default: .microphone
            }
            problem = nil
            permission.openSystemSettings()
        }
    }

    private func show(_ pill: Pill, for time: Duration?) {
        briefTimer?.cancel()
        brief = pill
        guard let time else { return }
        briefTimer = Task {
            try? await Task.sleep(for: time)
            if !Task.isCancelled { brief = nil }
        }
    }

    private func hideBrief() {
        briefTimer?.cancel()
        brief = nil
    }

    var pill: Pill? {
        if isTyping { return .typing }
        if status.state == .needsYou, let question = status.question { return Pill(asking: question, number: status.questions) }
        let isBusy = [.thinking, .acting, .speaking].contains(status.state)
        if let problem, !isBusy { return problem.pill }
        if let download, !isSettingUp {
            let done = download.done / 1_000_000, total = download.total / 1_000_000
            return Pill(
                .acting, "Downloading my ears and voice", detail: "\(done) of \(total) MB, once only",
                fraction: Double(download.done) / Double(max(download.total, 1)))
        }
        if let notice = status.notice { return Pill(notice) }
        if let brief, !isBusy { return brief }
        return switch status.state {
        case .asleep: nil
        case .listening, .needsYou: Pill(hearing: status.heard)
        case .thinking: Pill(.thinking, isSlow ? "Still waiting" : "Thinking", button: .stop)
        case .acting: Pill(.acting, status.doing, detail: status.steps.count > 1 ? "Step \(status.steps.count)" : nil, button: .stop)
        case .paused: Pill(.paused, status.doing, button: .carryOn)
        case .speaking: Pill(.speaking, status.saying, button: .skip)
        }
    }

    var doing: String {
        let name = status.profile.name
        if problem?.stopsHer == true { return "\(name) couldn’t start" }
        if parts == nil { return "\(name) is getting ready" }
        return switch status.state {
        case .asleep: "\(name) is asleep"
        case .listening: "\(name) is listening"
        case .thinking: "\(name) is thinking"
        case .acting: "\(name) is working"
        case .paused: "\(name) is paused"
        case .speaking: "\(name) is speaking"
        case .needsYou: "\(name) needs your answer"
        }
    }

    var microphone: String {
        if isMuted { return "Microphone off" }
        if parts == nil { return "Microphone off until she’s ready" }
        if problem == .microphoneRefused { return "Microphone not allowed" }
        if status.state != .asleep { return "Microphone on" }
        return preferences.values.wakesByName ? "Waiting for “\(status.profile.wakePhrase)”" : "Listening when you press \(preferences.values.shortcut.name)"
    }
}

extension AppModel.Problem {
    var pill: Pill {
        switch self {
        case .microphoneRefused: Pill(.muted, "I can't hear you. Allow the microphone in System Settings.", detail: "You can still type", button: .openSettings)
        case .noMicrophone: Pill(.muted, "No microphone found. You can still type.", button: .dismiss)
        case .noAccessibility: Pill(.problem, "Allow Accessibility in System Settings, so I can press and type.", button: .openSettings)
        case .noScreenRecording: Pill(.problem, "Allow Screen Recording in System Settings, so I can see this app.", button: .openSettings)
        case .shortcutTaken: Pill(.problem, "macOS or another app uses my shortcut. My name and the menu bar still work.", button: .otherShortcut)
        case .downloadStopped: Pill(.problem, "The download stopped. Check the internet and try again.", button: .retry)
        case .downloadDamaged: Pill(.problem, "A downloaded file is damaged. Try again to replace it.", button: .retry)
        case .diskFull(let gigabytes): Pill(.problem, "I need \(gigabytes) GB of free space for my ears and voice.", button: .retry)
        case .notStarted: Pill(.problem, "My ears didn't start. Try again to check their files.", button: .retry)
        }
    }
}

extension Session.Chime {
    var sound: String {
        switch self {
        case .awake: "Funk"
        case .asleep: "Bottle"
        case .skipped: "Blow"
        case .stopped: "Pop"
        case .timedOut: "Submarine"
        case .question: "Glass"
        }
    }
}

private struct GuardedHands: Hands {
    let computer: Computer
    let mayAct: @Sendable () async -> Bool
    let maySee: @Sendable () async -> Bool
    private static let refused = "Allow Accessibility in System Settings first."

    func place() async -> String { await computer.place() }
    func look() async throws -> Snapshot {
        guard await mayAct() else { throw Problem(Self.refused) }
        return try await computer.lookAhead()
    }
    func prepare() async { await computer.prepare() }
    func answer() async -> AssistantAnswer? { await computer.answer() }
    func photograph() async throws -> Photograph {
        guard await maySee() else { throw Problem("Screen Recording isn’t allowed yet, so I can’t see this app.") }
        return try await computer.photograph()
    }
    func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome {
        await mayAct() ? await computer.perform(command, for: request) : .done
    }
    func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome {
        await mayAct() ? await computer.perform(action, for: request) : .problem(Self.refused)
    }
}
