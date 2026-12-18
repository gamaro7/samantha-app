import AppKit
import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaSession
import SamanthaSpeech
import Synchronization

@MainActor
@Observable
public final class AppModel {
    enum Problem: Equatable {
        case microphoneRefused, noMicrophone, noAccessibility, shortcutTaken, oldSamantha
        case downloadStopped, downloadDamaged, diskFull(gigabytes: Int), notStarted

        var stopsHer: Bool {
            switch self {
            case .downloadStopped, .downloadDamaged, .diskFull, .notStarted: true
            case .microphoneRefused, .noMicrophone, .noAccessibility, .shortcutTaken, .oldSamantha: false
            }
        }
    }

    private struct Parts {
        let session: Session
        let listener: Listener
        let speaker: Speaker
        let kokoro: KokoroVoice?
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
    var isSettingUp = false

    @ObservationIgnored let meter = Meter()
    @ObservationIgnored private let audio = AudioEngine()
    private var parts: Parts?
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var microphoneName: String?
    @ObservationIgnored private var isMicrophoneStale = false
    @ObservationIgnored private var isUpdatingMicrophone = false
    private(set) var isMicrophoneOn = false
    @ObservationIgnored private var isCalled = false
    @ObservationIgnored private var briefTimer: Task<Void, Never>?
    @ObservationIgnored private var slowTimer: Task<Void, Never>?
    @ObservationIgnored private var hasWarnedAboutOld = false
    @ObservationIgnored private let overlay = OverlayWindow()
    @ObservationIgnored private var monitor: InputMonitor?
    let spent = Spent()
    let ai = AISettings()
    let preferences = Preferences()
    let updates = Updates()
    @ObservationIgnored var openSettings: (SettingsPane?) -> Void = { _ in }
    @ObservationIgnored private var keys: Shortcut?

    public init(_ store: ProfileStore) {
        self.store = store
        known = Known(store.profiles)
        let saved = UserDefaults.standard.string(forKey: "profile") ?? ProfileStore.standard
        status = Session.Status(profile: store[saved] ?? store.profiles[0])
    }

    private var wantsMicrophone: Bool {
        get { !UserDefaults.standard.bool(forKey: "muted") && (preferences.values.wakesByName || isCalled || trial != nil) }
        set { UserDefaults.standard.set(!newValue, forKey: "muted") }
    }

    func start() {
        Task { await prepare() }
        Task { for await change in audio.changes { await changed(change) } }
        let keys = Shortcut(act: { [weak self] in self?.shortcut($0) }, hold: { [weak self] in self?.shortcutIsDown($0) })
        self.keys = keys
        if !keys.use(preferences.values.shortcut) { problem = .shortcutTaken }
        preferences.changed = { [weak self] in self?.preferencesChanged(from: $0) }
        updates.checkDaily()
    }

    private func preferencesChanged(from old: Preferences.Values) {
        let new = preferences.values
        if new.shortcut != old.shortcut {
            if keys?.use(new.shortcut) == false { problem = .shortcutTaken } else if problem == .shortcutTaken { problem = nil }
        }
        guard let parts else { return }
        let habits = preferences.habits(profiles)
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
        if isFirstTime { show(Pill(.speaking, "Ready. Say “\(status.profile.wakePhrase)”."), for: .seconds(8)) }
        await updateMicrophone()
        warnAboutOldSamantha()
    }

    private func load() async throws {
        let profiles = profiles, known = known
        async let ears = Listener.load { text in Session.isComplete(text, profiles: known.profiles.withLock { $0 }) }
        async let kokoro = try? KokoroVoice.load(voices: Set(profiles.map(\.voice)))
        let listener = try await ears
        let voice = await kokoro, speaker = Speaker(output: audio, voice: voice)
        let computer = Computer(draw: { [weak self] marks in await self?.show(marks) })
        await computer.use(preferences.values.rules)
        let session = Session(
            profiles: profiles, active: status.profile, habits: preferences.habits(profiles), brain: ai.brain, voice: speaker, ears: listener,
            hands: GuardedHands(computer: computer) { [weak self] in await self?.mayAct() == true },
            mayAsk: { [weak self] in await self?.spent.isLimitReached != true })
        parts = Parts(session: session, listener: listener, speaker: speaker, kokoro: voice, computer: computer)
        ai.changed = { Task { await session.changedAI() } }
        monitor = InputMonitor { event in
            Task {
                switch event {
                case .stop: await session.stop()
                case .takeover: await session.userTookOver()
                }
            }
        }

        Task { for await update in session.updates { received(update) } }
        Task.detached { [weak self] in
            for await event in listener.events where await self?.isTrying(event) != true { await session.heard(event) }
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

    private func received(_ update: Session.Update) {
        switch update {
        case .chime(let chime): if preferences.values.hasChimes { NSSound(named: chime.sound)?.play() }
        case .used(let usage): spent.add(usage)
        case .exchanged(let asked, let answered):
            if preferences.values.keepsTranscripts { try? OwnData.keep(asked: asked, answered: answered, by: status.profile.name) }
        case .status(let new):
            let old = status
            status = new
            if new.profile != old.profile { UserDefaults.standard.set(new.profile.id, forKey: "profile") }
            if new.state != .asleep, old.state == .asleep {
                warnAboutOldSamantha()
            } else if new.state == .asleep, old.state != .asleep, isCalled {
                isCalled = false
                if !preferences.values.wakesByName { Task { await updateMicrophone() } }
            }
            monitor?.isWorking = new.isWorking && new.state != .needsYou && Computer.isAllowed
            guard new.state != old.state else { return }
            monitor?.isOn = new.state != .asleep && Computer.isAllowed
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

    private func warnAboutOldSamantha() {
        guard !hasWarnedAboutOld else { return }
        Task {
            guard await Task.detached(operation: { OldSamantha.isListening() }).value, !hasWarnedAboutOld else { return }
            (hasWarnedAboutOld, problem) = (true, .oldSamantha)
        }
    }

    func setMuted(_ muted: Bool) {
        wantsMicrophone = !muted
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
                if await !AudioEngine.askForMicrophone() { problem = .microphoneRefused } else if wantsMicrophone {
                    do {
                        try await audio.start(listening: true)
                        (isOn, microphoneName) = (true, AudioEngine.microphoneName)
                    } catch { problem = .noMicrophone }
                }
            }
            do {
                if !isOn { try await audio.start(listening: false) }
                await parts.speaker.playAgain()
            } catch { await parts.session.stop() }
            isMicrophoneOn = isOn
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

    func bringOverOldSettings(from file: URL = OldSettings.file) -> String? {
        guard !UserDefaults.standard.bool(forKey: "readOldSettings") else { return nil }
        UserDefaults.standard.set(true, forKey: "readOldSettings")
        guard let data = try? Data(contentsOf: file), let old = OldSettings(data, profiles: profiles) else { return nil }
        if store[old.profile.id] != old.profile { try? save(old.profile) }
        use(old.profile.id)
        preferences.values.writesIn = old.writesIn
        if let goesBack = old.goesBack { preferences.values.rules.goesBack = goesBack }
        let rest = old.notNeeded.isEmpty ? "" : " These aren’t needed any more: \(old.notNeeded.formatted())."
        return "I brought over the settings of the earlier version.\(rest)"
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
        if let kokoro = parts.kokoro { Task.detached(priority: .utility) { for voice in voices { try? await kokoro.prepare(voice) } } }
    }

    func tryVoice(_ voice: String, as name: String) async -> Bool {
        guard let parts, let kokoro = parts.kokoro else { return false }
        do { try await kokoro.prepare(voice) } catch { return false }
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
        try await OwnData.deleteAll()
        NSApp.terminate(nil)
    }

    func screenLocked() {
        type(nil)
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
        case .connect, .signIn, .otherAI:
            Task { await session?.dismiss() }
            if button == .signIn, let provider = ai.connection?.provider { ai.edit(provider) }
            openSettings(.ai)
        case .dismiss: if problem != nil { problem = nil } else { Task { await session?.dismiss() } }
        case .unmute: setMuted(false)
        case .otherShortcut:
            problem = nil
            openSettings(.general)
        case .retry:
            let deep = problem == .downloadDamaged || problem == .notStarted
            Task { await prepare(deep: deep) }
        case .openSettings:
            let page = problem == .noAccessibility ? "Privacy_Accessibility" : "Privacy_Microphone"
            problem = nil
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)")!)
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
        if status.isMuted || parts == nil { return "Microphone off" }
        return status.state == .asleep ? "Waiting for “\(status.profile.wakePhrase)”" : "Microphone on"
    }
}

extension AppModel.Problem {
    var pill: Pill {
        switch self {
        case .microphoneRefused: Pill(.muted, "I can't hear you. Allow the microphone in System Settings.", detail: "You can still type", button: .openSettings)
        case .noMicrophone: Pill(.muted, "No microphone found. You can still type.", button: .dismiss)
        case .noAccessibility: Pill(.problem, "Allow Accessibility in System Settings, so I can press and type.", button: .openSettings)
        case .shortcutTaken: Pill(.problem, "Another app uses my shortcut. My name and the menu bar still work.", button: .otherShortcut)
        case .oldSamantha: Pill(.problem, "The old Samantha is listening too. Quit it, or you'll get two answers.", button: .dismiss)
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
    private static let refused = "Allow Accessibility in System Settings first."

    func place() async -> String { await computer.place() }
    func look() async throws -> Snapshot {
        guard await mayAct() else { throw Problem(Self.refused) }
        return try await computer.lookAhead()
    }
    func prepare() async { await computer.prepare() }
    func answer() async -> AssistantAnswer? { await computer.answer() }
    func photograph() async throws -> Photograph { try await computer.photograph() }
    func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome {
        await mayAct() ? await computer.perform(command, for: request) : .done
    }
    func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome {
        await mayAct() ? await computer.perform(action, for: request) : .problem(Self.refused)
    }
}
