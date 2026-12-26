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
package final class AppModel {
    package enum Problem: Equatable {
        case notAllowed(Permission), noMicrophone, silentMicrophone, notConnected(SoundUse, String), shortcutTaken
        case downloadStopped, downloadDamaged, diskFull(gigabytes: Int), notStarted

        var stopsHer: Bool {
            switch self {
            case .downloadStopped, .downloadDamaged, .diskFull, .notStarted: true
            case .notAllowed, .noMicrophone, .silentMicrophone, .notConnected, .shortcutTaken: false
            }
        }
    }

    private struct Parts {
        let session: Session
        let listener: any SpeechEars
        let speaker: Speaker
        let route: SpeechRoute
        let voice: Result<VoiceHelper, VoiceFailure>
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
    package private(set) var status: Session.Status {
        didSet { if status.profile.accentColor != oldValue.profile.accentColor { cover.wear(coverShown, accent: status.profile.accentColor); face?.dress(status.profile.accentColor) } }
    }
    package var problem: Problem?
    private(set) var isTyping = false
    package var download: ModelStore.Progress?
    private var brief: Pill?
    private var putAway: Pill?
    private var phone: Pill?
    var isMenuOpen = false
    private var isSlow = false
    var trial: WakeTrial?
    package var isReady: Bool { parts != nil }
    private(set) var allowed: Set<Permission> = []
    var missing: Permission? { Permission.allCases.first { !allowed.contains($0) } }
    private(set) var soundDevices = SoundDevices.now
    var lostDevice: Problem? {
        if wantsMicrophone, let microphone = absent(.microphone) { return .notConnected(.microphone, microphone.name) }
        return absent(.speaker).map { .notConnected(.speaker, $0.name) }
    }
    var canHear: Bool { missing == nil && absent(.microphone) == nil && problem != .noMicrophone && problem != .silentMicrophone }
    var isSettingUp = false

    @ObservationIgnored let meter = Meter()
    @ObservationIgnored private let audio: any SoundEngine
    @ObservationIgnored private let heard: AsyncStream<AudioEngine.Frame>
    private var parts: Parts?
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var microphoneName: String?
    @ObservationIgnored private var knownSilent: Set<String> = []
    @ObservationIgnored private var isMicrophoneStale = false
    @ObservationIgnored private var isUpdatingMicrophone = false
    package private(set) var isMicrophoneOn = false
    private(set) var isMuted = UserDefaults.standard.bool(forKey: "isMuted")
    @ObservationIgnored private var isLeaving = false
    private var isCalled = false
    @ObservationIgnored private var wasLocked = false
    @ObservationIgnored private var briefTimer: Task<Void, Never>?
    @ObservationIgnored private var slowTimer: Task<Void, Never>?
    @ObservationIgnored private let overlay = OverlayWindow()
    @ObservationIgnored private var monitor: InputMonitor?
    let spent = Spent()
    let ai: AISettings
    let preferences: Preferences
    let updates = Updates()
    let remote: RemoteService
    @ObservationIgnored private let phoneEars = PhoneEars()
    @ObservationIgnored private let toPhone = AsyncStream<SpeechRoute.ToPhone>.makeStream()
    @ObservationIgnored private(set) var cover: CoverKeeper!
    @ObservationIgnored private var unlocking: Task<String?, Never>?
    @ObservationIgnored private let own: OwnData
    let history: History, recall: Recall, lessons: Lessons
    private(set) var pastChanged = 0 { didSet { remote.refreshSettings() } }
    @ObservationIgnored var makeSettings: () -> Void = {}
    @ObservationIgnored var openSettings: (SettingsPane?) -> Void = { _ in }
    @ObservationIgnored var openSetup: () -> Void = {}
    @ObservationIgnored var iconFromRight: (() -> Double?)?
    @ObservationIgnored var openHistory: (HistoryTab) -> Void = { _ in }
    @ObservationIgnored private var keys: Shortcut?
    @ObservationIgnored private let keepAwake = KeepAwake("Keep this Mac awake")
    @ObservationIgnored let login = OpenAtLogin()
    @ObservationIgnored package private(set) var face: FaceKeeper?
    @ObservationIgnored private var layout = Backdrop.layout

    package convenience init(_ store: ProfileStore, in folder: URL) { self.init(store, Preferences(), own: OwnData(folder: folder)) }

    init(
        _ store: ProfileStore, _ preferences: Preferences, own: OwnData, ai: AISettings? = nil, hearing: AsyncStream<AudioEngine.Frame>? = nil,
        cover: CoverKeeper? = nil, audio: any SoundEngine = AudioEngine(), isLocked: @escaping @MainActor () -> Bool = { ScreenLock.isLocked }
    ) {
        (self.store, self.preferences, self.own, self.audio, heard) = (store, preferences, own, audio, hearing ?? audio.frames)
        (self.ai, remote) = (ai ?? AISettings(folder: own.folder), RemoteService(own))
        (history, recall, lessons) = (History(folder: own.history), Recall(file: own.memories), Lessons(file: own.lessons))
        known = Known(store.profiles)
        let saved = UserDefaults.standard.string(forKey: "profile") ?? ProfileStore.standard
        status = Session.Status(profile: store[saved] ?? store.profiles[0])
        self.cover = cover ?? ownCover(isLocked)
        wasLocked = self.isLocked
        wireCover()
        wireRemote()
        updates.leave = { [weak self] in await self?.leave() == true }
        updates.comeBack = { [weak self] in await self?.comeBack() }
        updates.arguments = { [weak self] in self?.isMuted == true ? ["-isMuted", "YES"] : [] }
    }

    private var isLocked: Bool {
        access(keyPath: \.isLocked)
        return cover.isMacLocked
    }

    private var isUserHere: Bool { !isLocked && !cover.isUp && phone == nil }

    private var wantsMicrophone: Bool { isUserHere && !isMuted && !isLeaving && missing == nil && (preferences.values.wakesByName || isCalled || trial != nil) }

    func start() {
        Task { await prepare() }
        Task { await ai.findLevels() }
        lookAtLogin()
        follow(.now)
        Task {
            await audio.watch()
            for await change in audio.changes { await changed(change) }
        }
        let keys = Shortcut(act: { [weak self] in self?.shortcut($0) }, hold: { [weak self] in self?.shortcutIsDown($0) })
        self.keys = keys
        takeShortcut()
        preferences.changed = { [weak self] in self?.preferencesChanged(from: $0) }
        (keepAwake.isOn, keepAwake.keepsDisplayOn) = (preferences.values.keepsMacAwake, !isLocked)
        if preferences.values.isRemoteOn, RemoteService.isSupported { remote.start() }
        Task { [weak self] in
            while true {
                self?.updates.checkDaily()
                try? await Task.sleep(for: .seconds(3_600))
            }
        }
        Task { [weak self] in
            for second in 0... {
                guard let self else { return }
                recheckLock()
                let isWhole = missing != nil || second % 5 == 0
                recheckPermissions(await Permission.allowed(checking: isWhole ? Permission.allCases : [.accessibility], known: allowed))
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func lookAtLogin() {
        Task {
            await login.look()
            remote.refreshSettings()
        }
    }

    func recheckPermissions(_ now: Set<Permission>) {
        guard now != allowed else { return }
        let couldWork = missing == nil
        allowed = now
        if !now.contains(.accessibility) { leaveCover(Cover.Failure.notAllowed.explained) }
        remote.followReadiness()
        if let missing {
            if !isSettingUp { problem = .notAllowed(missing) }
            if let session = parts?.session { Task { await session.stop() } }
        } else if case .notAllowed = problem {
            problem = nil
        }
        guard couldWork != (missing == nil) else { return }
        Task { await updateMicrophone() }
        if missing == nil, !isSettingUp { greet() }
    }

    private func askForMissing() -> Permission? {
        if let missing { problem = .notAllowed(missing) }
        return missing
    }

    private func ownCover(_ isLocked: @escaping @MainActor () -> Bool) -> CoverKeeper {
        let shown = Cover()
        shown.guardEnded = { [weak self] in self?.leaveCover("The program that locks this Mac if Samantha stops has stopped itself, so this Mac locked.") }
        func mayLock() throws {
            guard AccessibilityAccess.isAllowed else { throw Cover.Failure.notAllowed }
            try ScreenLock.key()
        }
        return CoverKeeper(shown, .init(mayLock: mayLock, isLocked: isLocked, lock: { [weak self] in
            self?.unlocking?.cancel()
            _ = await self?.unlocking?.value
            guard !isLocked() else { return }
            try mayLock()
            try await ScreenLock.lock()
        }, hold: { [weak self] on in
            self?.monitor?.isCovered = on
            return self?.monitor?.isHolding == true
        }))
    }

    private func wireCover() {
        cover.changed = { [weak self] in self?.covered($0) }
        cover.failed = { [weak self] problem in
            log.error("The Mac didn’t lock: \(problem, privacy: .public)")
            self?.remote.disconnect(saying: problem)
            self?.show(Pill(.problem, problem), for: nil)
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.layout != Backdrop.layout else { return }
                self.layout = Backdrop.layout
                self.displaysChanged()
            }
        }
    }

    func displaysChanged() {
        leaveFace()
        guard cover.isUp else { return }
        cover.fit(coverShown, accent: status.profile.accentColor)
        if !isLocked { leaveCover("A display changed at this Mac, so it locked.") }
    }

    private var coverShown: Cover.Look? { cover.hidesScreens ? preferences.values.coverLook : nil }

    private func covered(_ on: Bool) {
        recheckLock()
        Task { await updateMicrophone() }
        guard let parts else { return }
        let send = toPhone.continuation
        let phone: @Sendable (SpeechRoute.ToPhone) -> Void = { say in _ = send.yield(say) }
        Task {
            await parts.session.wearsCover(on)
            await parts.route.usePhone(on ? phone : nil)
            await parts.speaker.playAgain()
        }
    }

    private func raiseCover(_ look: Cover.Look?) throws {
        leaveFace()
        try cover.raise(look, accent: status.profile.accentColor)
    }

    func coverScreens() throws {
        do { try raiseCover(preferences.values.coverLook) } catch { throw SamanthaCore.Problem(error.explained) }
    }

    func lockMac() async throws {
        do { try await cover.lockNow() } catch { throw Task.isCancelled ? error : SamanthaCore.Problem(error.explained) }
    }

    func choose(_ action: Action) {
        guard let computer = parts?.computer else { return }
        Task { if case .problem(let why, _) = await computer.perform(chosenByHand: action) { show(Pill(.problem, why), for: nil) } }
    }

    func leaveCover(_ why: String) {
        guard cover.isUp else { return }
        log.notice("\(why, privacy: .public)")
        remote.shutOut(saying: why)
        cover.lock()
    }

    private func wireRemote() {
        remote.session = { [weak self] in self?.parts?.session }
        remote.status = { [weak self] in self?.status }
        remote.hidden = { [weak self] in self?.preferences.values.rules.neverSeen ?? [] }
        remote.turn = { [weak self] in self?.preferences.values.isRemoteOn = $0 }
        remote.unlock = { [weak self] in await self?.unlock() }
        remote.showPane = { [weak self] in self?.openSettings(.remote) }
        remote.phoneChanged = { [weak self] name in
            self?.phone = name.map { Pill.phone($0, since: .now) }
            Task { await self?.updateMicrophone() }
            if name != nil { self?.lookAtLogin() }
            guard let session = self?.parts?.session else { return }
            Task { await session.isUsed(from: name) }
        }
        remote.settings = { [weak self] in await self?.settingRows() ?? [] }
        remote.edit = { [weak self] name, wanted in self?.edit(name, wanted) }
        remote.talks = { [weak self] on in self?.phoneTalks(on) }
        remote.heard = { [phoneEars] samples, rate in phoneEars.hear(samples, rate: rate) }
        remote.notReady = { [weak self] in self.flatMap { $0.notReady(isLoaded: $0.parts != nil) } }
        remote.inCharge = { [weak self] on in self?.phoneInCharge(on) }
        remote.played = { [weak self] id in
            guard let route = self?.parts?.route else { return }
            Task { await route.played(id) }
        }
        remote.unheard = { [weak self] in
            guard let route = self?.parts?.route else { return }
            Task { await route.unheard() }
        }
        Task { [remote, said = toPhone.stream] in for await say in said { remote.speak(say) } }
    }

    func phoneInCharge(_ on: Bool) {
        guard on != cover.isDeviceInCharge else { return }
        cover.isDeviceInCharge = on
        guard on else { return }
        do {
            try raiseCover(preferences.values.cover)
        } catch {
            log.error("The cover failed: \(error.explained, privacy: .public)")
            remote.disconnect(saying: error.explained + (AccessibilityAccess.isAllowed ? " So this Mac locked." : ""))
            cover.lock()
        }
    }

    private func unlock() async -> String? {
        guard cover.isUp, monitor?.isHolding == true, let computer = parts?.computer else { return "Not ready yet. Try again in a moment." }
        let work = Task { [remote] () -> String? in
            do {
                guard case .problem(let why, _) = await computer.unlock(try await remote.password.opened(), isCheckedByFaceID: true) else { return nil }
                return why
            } catch { return error.explained }
        }
        unlocking = work
        return await work.value
    }

    private func startFace(_ session: Session, _ computer: Computer) -> FaceKeeper {
        let screen = FaceToFace(status.profile.accentColor) { [weak self, meter] scene in FaceView(scene, pill: { self?.pill }, level: { meter.level }) }
        let face = FaceKeeper(screen, { [preferences] in
            let values = preferences.values
            return FaceKeeper.Choices(isOn: values.hasFace, after: 60 * values.faceAfter, showsWork: values.showsWork, neverSeen: values.rules.neverSeen)
        }, isAllowed: { [weak self] in
            guard let self else { return false }
            return missing == nil && !isSettingUp && !isTyping && !cover.isUp && !isLocked
        })
        face.hold = { [weak self] on in
            self?.monitor?.isFaceUp = on
            return self?.monitor?.isHolding == true
        }
        face.tell = { on in Task { await session.showsFace(on) } }
        face.forget = { await computer.forget() }
        return face
    }

    private func leaveFace() { Task { await face?.leave() } }

    private func phoneTalks(_ on: Bool) {
        guard let parts, phoneEars.talk(on) else { return }
        Task {
            await parts.listener.keepOpen(on)
            if on { await parts.session.listen() } else { await parts.session.finishTalking() }
        }
    }

    private func takeShortcut() {
        if keys?.use(preferences.values.shortcut) == false { problem = .shortcutTaken } else if problem == .shortcutTaken { problem = nil }
    }

    func preferencesChanged(from old: Preferences.Values) {
        let new = preferences.values
        keepAwake.isOn = new.keepsMacAwake
        if new.isRemoteOn != old.isRemoteOn {
            if new.isRemoteOn, RemoteService.isSupported { remote.start() } else {
                remote.turnedOff()
                leaveCover("Remote was turned off, so this Mac locked.")
            }
        }
        if new.shortcut != old.shortcut {
            takeShortcut()
            monitor?.hers = new.shortcut.press
        }
        if new.cover != old.cover { cover.wear(new.cover, accent: status.profile.accentColor) }
        if old.hasFace, !new.hasFace { leaveFace() }
        remote.refreshSettings()
        if (new.pillPlace, new.pillSize, new.isMenuBarOnly) != (old.pillPlace, old.pillSize, old.isMenuBarOnly) { show(Pill(.speaking, "I’ll be here"), for: .seconds(3)) }
        guard let parts else { return }
        let habits = preferences.habits(profiles)
        if new.historyDays != old.historyDays { Task { await keepHistory() } }
        if new.remembers != old.remembers { Task { await useMemories() } }
        Task {
            await parts.session.use(habits)
            await parts.computer.use(new.rules)
            if new.wakesByName != old.wakesByName || new.sound != old.sound { await updateMicrophone() }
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
            case Download.Failure.damaged: .downloadDamaged
            default: .downloadStopped
            }
        }
        if isFirstTime { show(Pill(.thinking, "Getting ready", detail: "The first time takes a few minutes"), for: nil) }
        makeSettings()
        do {
            try await load()
        } catch {
            hideGettingReady()
            return problem = .notStarted
        }
        hideGettingReady()
        await updateMicrophone()
        if !isSettingUp { greet() }
        if case .failure(let failure) = parts?.voice {
            log.error("The voice didn’t load: \(failure.description, privacy: .public)")
            show(Pill(.problem, "My voice didn’t load: \(failure.description)"), for: nil)
        }
    }

    private static func startVoice(_ voices: Set<String>) async -> Result<VoiceHelper, VoiceFailure> {
        do { return .success(try await VoiceHelper.start(voices: voices)) } catch { return .failure(VoiceFailure(error)) }
    }

    private func load() async throws {
        let profiles = profiles, known = known
        async let ears = Listener.load(
            wakePhrases: { known.profiles.withLock { $0.map(WakePhrase.init) } },
            isComplete: { text in Session.isComplete(text, profiles: known.profiles.withLock { $0 }) })
        async let helper = Self.startVoice(Set(profiles.map(\.voice)))
        await begin(hearingWith: try await ears, await helper)
        await useMemories()
        Task { await keepHistory() }
        Task { await settle() }
    }

    func begin(hearingWith listener: any SpeechEars, _ voice: Result<VoiceHelper, VoiceFailure>) async {
        let route = SpeechRoute(mac: audio), speaker = Speaker(output: route, voice: voice.map { $0 })
        let computer = Computer(
            draw: { [weak self] marks in await self?.show(marks) }, acts: { [weak self] spot, asks in await self?.remote.acts(at: spot, asks: asks) },
            showSettings: { [weak self] pane in await self?.show(pane) },
            cover: { [weak self] in try await self?.coverScreens() }, lock: { [weak self] in try await self?.lockMac() })
        await computer.use(preferences.values.rules)
        let hands = GuardedHands(computer: computer, missing: { [weak self] in await self?.askForMissing() }, face: { [weak self] in await self?.face })
        let session = Session(
            profiles: profiles, active: status.profile, habits: preferences.habits(profiles), brain: ai.brain, voice: speaker, ears: listener,
            hands: hands,
            history: history, lessons: lessons, mayAsk: { [weak self] in await self?.spent.isLimitReached != true },
            settings: { [weak self] in await self?.ownSettings() ?? [] })
        parts = Parts(session: session, listener: listener, speaker: speaker, route: route, voice: voice, computer: computer)
        ai.changed = { Task { await session.changedAI() } }
        monitor = InputMonitor { [weak self] event in
            Task {
                switch event {
                case .stop: await session.stop()
                case .takeover: await session.userTookOver()
                case .touched:
                    self?.leaveFace()
                    self?.leaveCover("Someone touched this Mac, so it locked.")
                }
            }
        }
        monitor?.hers = preferences.values.shortcut.press
        face = startFace(session, computer)
        remote.followReadiness()

        Task { for await update in session.updates { await received(update) } }
        Task.detached { [weak self, phoneEars] in
            for await heard in listener.events where await self?.isTrying(heard) != true {
                guard let (event, place) = phoneEars.placed(heard) else { continue }
                switch event {
                case .started: log.info("Hearing speech")
                case .finished(let text, _):
                    log.info("Heard \(text, privacy: .private)")
                    phoneEars.ended()
                    if place == .phone { await self?.remote.echo(text) }
                case .nothing:
                    log.info("Heard nothing")
                    phoneEars.ended()
                case .failed(let problem): log.error("Hearing failed: \(problem, privacy: .public)")
                case .partial, .paused: break
                }
                if case .finished = event, place == .phone, await self?.isLocked == true {
                    await self?.remote.askToUnlock()
                } else {
                    await session.heard(event, from: place)
                }
            }
        }
        Task.detached { for await event in speaker.events { await session.voice(event) } }
        Task.detached(priority: .high) { [heard, meter, phoneEars] in
            await Self.listen(to: heard, with: listener, for: session) { frame in
                meter.add(Double(frame.level))
                return phoneEars.place == .mac
            }
        }
        Task.detached(priority: .high) { [phoneEars] in await Self.listen(to: phoneEars.frames, with: listener, for: session) { _ in true } }
    }

    private nonisolated static func listen(
        to frames: AsyncStream<AudioEngine.Frame>, with listener: any SpeechEars, for session: Session, counts: @Sendable (AudioEngine.Frame) -> Bool
    ) async {
        var isDeaf = false
        for await frame in frames where counts(frame) {
            do {
                try await listener.hear(frame)
                isDeaf = false
            } catch {
                if !isDeaf { await session.heard(.failed(error.localizedDescription)) }
                isDeaf = true
            }
        }
    }

    private func show(_ pane: SettingsPane?) { openSettings(pane) }

    private func show(_ marks: [Computer.Mark]) { overlay.show(marks, status.profile) }

    private func received(_ update: Session.Update) async {
        switch update {
        case .chime(let chime): if preferences.values.hasChimes, !cover.isUp, absent(.speaker) == nil { chime.play(on: preferences.values.sound.speaker) }
        case .used(let usage): spent.add(usage)
        case .happened(let moment):
            if preferences.values.historyDays > 0 { try? await history.add(moment) }
            if preferences.values.remembers { await recall.add(moment) }
            remote.record(moment)
            pastChanged += 1
        case .conversationEnded: Task { await settle() }
        case .face(let wish): Task { await face?.wish(wish) }
        case .status(let new):
            let old = status
            status = new
            remote.follow(new)
            if new.state != old.state { log.notice("Now \(String(describing: new.state), privacy: .public)") }
            if new.profile != old.profile {
                UserDefaults.standard.set(new.profile.id, forKey: "profile")
                remote.refreshSettings()
            }
            if old.state == .asleep, new.state != .asleep { lookAtLogin() }
            if new.state == .asleep, old.state != .asleep, isCalled {
                isCalled = false
                if !preferences.values.wakesByName { Task { await updateMicrophone() } }
            }
            monitor?.isWorking = new.isWorking && new.state != .needsYou && AccessibilityAccess.isAllowed
            monitor?.isBusy = [.thinking, .acting, .speaking].contains(new.state) && AccessibilityAccess.isAllowed
            if let face { Task { await face.follow(new) } }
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
        guard let parts, !UserDefaults.standard.bool(forKey: "greeted"), askForMissing() == nil else { return }
        UserDefaults.standard.set(true, forKey: "greeted")
        let keys = preferences.values.shortcut.name, phrase = status.profile.wakePhrase
        let how = preferences.values.wakesByName && isMicrophoneOn ? "Say “\(phrase)”, or press \(keys)" : "Press \(keys)"
        show(Pill(.speaking, "Ready. \(how).", detail: "I’m in the menu bar"), for: .seconds(12))
        let spoken = preferences.values.wakesByName && isMicrophoneOn ? "Say \(phrase) whenever you need me, and \(status.profile.goodbye) when you’re done." : "Press \(keys) whenever you need me."
        Task { await parts.session.tryVoice("Hi, I’m \(status.profile.name). \(spoken)", status.profile.voice) }
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        Task {
            await updateMicrophone()
            if muted { show(Pill(.muted, "Microphone off", button: .unmute), for: .seconds(3)) } else { hideBrief() }
        }
    }

    private func updateMicrophone() async {
        phoneEars.closeMac(!isUserHere)
        guard let parts else { return }
        func tell(isOn: Bool) async { await parts.session.hears(isOn || phone != nil && !isMuted, isMuted: isMuted) }
        isMicrophoneStale = true
        guard !isUpdatingMicrophone else { return }
        isUpdatingMicrophone = true
        defer { isUpdatingMicrophone = false }
        while isMicrophoneStale {
            isMicrophoneStale = false
            if problem == .noMicrophone || problem == .silentMicrophone { problem = nil }
            if !wantsMicrophone { await tell(isOn: false) }
            if phoneEars.place != .phone { try? await parts.listener.reset() }
            var isOn = false
            if wantsMicrophone, absent(.microphone) == nil {
                do {
                    try await audio.start(listening: true, on: preferences.values.sound)
                    (isOn, microphoneName) = (true, await audio.microphoneName)
                } catch {
                    log.error("Microphone didn’t start: \(String(describing: error), privacy: .public)")
                    problem = .noMicrophone
                }
            }
            do {
                if !isOn { try await audio.start(listening: false, on: preferences.values.sound) }
                await parts.speaker.playAgain()
            } catch {
                log.error("Her voice didn’t start: \(String(describing: error), privacy: .public)")
                await parts.session.stop()
            }
            isMicrophoneOn = isOn
            let echo = await audio.cancelsEcho ? "echo cancelled" : "echo not cancelled", name = await audio.microphoneName ?? "none"
            log.notice("Microphone \(isOn ? "on" : "off", privacy: .public), \(name, privacy: .public), \(echo, privacy: .public), problem \(String(describing: self.problem ?? self.lostDevice), privacy: .public)")
            await tell(isOn: isOn)
        }
    }

    func changed(_ change: AudioEngine.Change) async {
        switch change {
        case .restarted(let name):
            if wantsMicrophone, !isMicrophoneOn { return await updateMicrophone() }
            if problem == .silentMicrophone { problem = nil }
            await parts?.speaker.playAgain()
            if let name, let old = microphoneName, name != old, status.state != .asleep { show(Pill(.listening, "Switched to \(name)"), for: .seconds(3)) }
            microphoneName = name ?? microphoneName
        case .failed: await updateMicrophone()
        case .silent(let microphone):
            log.notice("The microphone gives no sound")
            guard wantsMicrophone, problem == nil, knownSilent.insert(microphone).inserted else { return }
            problem = .silentMicrophone
        case .sounds:
            log.notice("The microphone gives sound again")
            if problem == .silentMicrophone { problem = nil }
        case .devices(let now): follow(now)
        }
    }

    private func follow(_ now: SoundDevices) {
        var values = preferences.values, back: String?
        for use in SoundUse.allCases {
            guard let chosen = values[use], let device = now[use].find(chosen.device.uid) else { continue }
            if chosen.usesMacs || absent(use) != nil { back = device.name }
            values[use] = ChosenDevice(device: device)
        }
        (soundDevices, preferences.values) = (now, values)
        remote.refreshSettings()
        if let back { show(Pill(.listening, "Switched to \(back)"), for: .seconds(3)) }
    }

    func shortcut(_ meaning: ShortcutGesture.Meaning) {
        guard !isLeaving else { return }
        guard let session = parts?.session else {
            if isPreparing, download == nil { show(Pill(.thinking, "Getting ready"), for: .seconds(3)) }
            return
        }
        guard askForMissing() == nil else { return }
        switch meaning.whenMuted(isMuted || phone != nil) {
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
            if wantsMicrophone, !isMicrophoneOn { await updateMicrophone() }
            if isMicrophoneOn { await session.listen() } else { await session.stop() }
        }
    }

    func type(_ text: String?) {
        isTyping = false
        guard let text, let session = parts?.session, askForMissing() == nil else { return }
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
        if case .success(let helper) = parts.voice { Task.detached(priority: .utility) { for voice in voices { try? await helper.prepare(voice) } } }
    }

    func tryVoice(_ voice: String, as name: String) async -> VoiceFailure? {
        guard let parts else { return VoiceFailure("Her voice is still loading") }
        do { try await parts.voice.get().prepare(voice) } catch { return VoiceFailure(error) }
        await parts.session.tryVoice("Hello, I’m \(name). This is how I sound.", voice)
        return nil
    }

    func tryPhrase(_ phrase: String?) {
        let wasOn = trial != nil
        trial = phrase.map { WakeTrial($0) }
        guard wasOn != (trial != nil), let parts else { return }
        Task {
            if trial != nil { await parts.session.sleep(because: .wakePhraseTrial) }
            if wantsMicrophone != isMicrophoneOn { await updateMicrophone() }
        }
    }

    func isTrying(_ event: HearingEvent) -> Bool {
        guard trial != nil else { return false }
        if case .finished(let text, _) = event { trial?.hear(text) }
        return true
    }

    func deleteEverything() async throws {
        await letGo()
        do {
            try await own.deleteAll()
        } catch {
            await takeBack()
            throw error
        }
        SamanthaApp.quit()
    }

    private func letGo() async {
        await parts?.session.stop()
        await audio.stop()
        await leaveRemote()
    }

    private func takeBack() async {
        await updateMicrophone()
        if preferences.values.isRemoteOn { remote.start() }
    }

    var isFree: Bool {
        status.state == .asleep && !isTyping && !isMenuOpen && !isSettingUp && !isPreparing && trial == nil && !cover.isUp && remote.visitor == nil && remote.pairing == .idle
            && face?.needsTime != true && !NSApplication.shared.windows.contains { $0.isSheet && $0.isVisible }
    }

    private func leave() async -> Bool {
        guard await parts?.session.isOnTask != true, isFree else { return false }
        isLeaving = true
        keys?.letGo()
        await letGo()
        return true
    }

    private func comeBack() async {
        guard isLeaving else { return }
        isLeaving = false
        takeShortcut()
        await takeBack()
    }

    private func leaveRemote() async {
        guard remote.isRunning else { return }
        remote.stop(saying: "\(status.profile.name) was closed on your Mac.")
        try? await Task.sleep(for: .seconds(1))
    }

    var needsTimeToQuit: Bool { cover.isUp || remote.visitor != nil || face?.needsTime == true }

    func quit() async -> Bool {
        await face?.quit()
        guard await cover.leave() else { return false }
        await leaveRemote()
        return true
    }

    package func recheckLock() {
        let isLocked = isLocked
        guard isLocked != wasLocked else { return }
        withMutation(keyPath: \.isLocked) { wasLocked = isLocked }
        Task { await updateMicrophone() }
        keepAwake.keepsDisplayOn = !isLocked
        guard isLocked else { return remote.unlocked() }
        remote.followLock()
        cover.settle()
        leaveFace()
        type(nil)
        sleep(because: .screenLocked)
    }

    func sleep(because reason: Session.SleepReason) {
        if let session = parts?.session { Task { await session.sleep(because: reason) } }
    }

    func press(_ button: Pill.Button) {
        let session = parts?.session
        switch button {
        case .raiseLimit:
            spent.raiseLimit()
            Task { await session?.dismiss() }
            show(Pill(.speaking, "Today’s limit is now \(spent.todaysLimit.formatted()) tokens. Ask me again."), for: .seconds(5))
        case .addCredit:
            Task { await session?.dismiss() }
            if let billing = ai.connection?.provider.billingPage { NSWorkspace.shared.open(billing) } else { openSettings(.ai) }
        case .connect, .changeKey, .aiSettings:
            Task { await session?.dismiss() }
            if button == .changeKey, let provider = ai.connection?.provider { ai.edit(provider) }
            openSettings(.ai)
        case .dismiss: if problem != nil { problem = nil } else if status.notice == nil, updates.pill != nil { updates.dismiss() } else { Task { await session?.dismiss() } }
        case .unmute: setMuted(false)
        case .useMacs: useMacs()
        case .disconnect: remote.disconnect()
        case .otherShortcut: openSettings(.general)
        case .download: updates.press(.download)
        case .retry:
            guard problem?.stopsHer == true else { return updates.press(.tryAgain) }
            let deep = problem == .downloadDamaged || problem == .notStarted
            Task { await prepare(deep: deep) }
        case .allow:
            guard case .notAllowed(let permission) = problem else { return }
            problem = nil
            permission.ask()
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

    private func hideGettingReady() { if brief?.form == .thinking { hideBrief() } }

    func tellUpdated() { show(.updated(to: Updates.current), for: .seconds(3)) }

    private func hideBrief() {
        briefTimer?.cancel()
        brief = nil
    }

    private var isAloud: Bool { cover.isUp || absent(.speaker) == nil }

    var pill: Pill? {
        if isTyping { return .typing }
        if status.state == .needsYou, let question = status.question { return Pill(asking: question, number: status.questions, answerBy: status.answerBy) }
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
        guard var pill = Pill(status, isSlow: isSlow) else { return lostDevice?.pill ?? updates.pill ?? phone }
        pill.isAloud = isAloud
        return pill
    }

    var floating: Pill? {
        guard preferences.values.isMenuBarOnly else { return pill }
        return pill.flatMap { $0.mustShow && !isMenuOpen && !isPutAway($0) ? $0 : nil }
    }

    func isPutAway(_ pill: Pill) -> Bool { pill == putAway }

    func putAway(_ pill: Pill) { putAway = pill }

    func forgetWhatIsOver() {
        if let putAway, ![problem?.pill, status.notice.map { Pill($0) }, brief, lostDevice?.pill, updates.pill, phone].contains(putAway) { self.putAway = nil }
    }

    func notReady(isLoaded: Bool) -> String? { isLoaded && missing == nil ? nil : doing }

    var doing: String {
        let name = status.profile.name
        if problem?.stopsHer == true { return "\(name) couldn’t start" }
        if let missing { return "\(name) needs \(missing.name)" }
        if parts == nil { return "\(name) is getting ready" }
        return switch status.state {
        case .asleep: "\(name) is asleep"
        case .listening: "\(name) is listening"
        case .thinking: status.steps.isEmpty ? "\(name) is thinking" : "\(name) is working"
        case .acting: "\(name) is working"
        case .paused: "\(name) is paused"
        case .speaking: "\(name) is speaking"
        case .needsYou: "\(name) needs your answer"
        }
    }

    var microphone: String {
        if isMuted || absent(.microphone) != nil { return "Microphone off" }
        if parts == nil { return "Microphone off until \(status.profile.name) is ready" }
        if status.state != .asleep { return "Microphone on" }
        return preferences.values.wakesByName ? "Waiting for “\(status.profile.wakePhrase)”" : "Listening when you press \(preferences.values.shortcut.name)"
    }
}

extension AppModel.Problem {
    var pill: Pill {
        switch self {
        case .notAllowed(let permission): Pill(.problem, "I need \(permission.name) to work.", button: .allow)
        case .noMicrophone: Pill(.muted, "No microphone found. You can still type.", button: .dismiss)
        case .silentMicrophone: Pill(.muted, "Your microphone is silent. You can type.", button: .dismiss)
        case .notConnected(.microphone, let name): Pill(.muted, "Can’t find \(name)", detail: "I can’t hear you until it’s back", button: .useMacs)
        case .notConnected(.speaker, let name): Pill(.problem, "Can’t find \(name)", detail: "My answers show as words", button: .useMacs)
        case .shortcutTaken: Pill(.problem, "macOS or another app uses my shortcut. My name and the menu bar still work.", button: .otherShortcut)
        case .downloadStopped: Pill(.problem, "The download stopped. Check the internet and try again.", button: .retry)
        case .downloadDamaged: Pill(.problem, "A downloaded file is damaged. Try again to replace it.", button: .retry)
        case .diskFull(let gigabytes): Pill(.problem, "I need \(gigabytes) GB of free space for my ears and voice.", button: .retry)
        case .notStarted: Pill(.problem, "My ears didn't start. Try again to check their files.", button: .retry)
        }
    }
}

extension Session.Chime {
    @MainActor func play(on speaker: String?) {
        let chime = NSSound(named: sound)
        chime?.playbackDeviceIdentifier = speaker
        chime?.play()
    }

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

struct GuardedHands: Hands {
    let computer: Computer
    let missing: @Sendable () async -> Permission?
    let face: @Sendable () async -> FaceKeeper?

    private func refusal() async -> String? { await missing().map { "Allow \($0.name) in System Settings first." } }

    func place() async -> String { await computer.place() }
    func settle() async -> String? { await computer.settle() }
    func look() async throws -> Snapshot {
        if let refusal = await refusal() { throw Problem(refusal) }
        await face()?.beforeLooking()
        return try await computer.lookAhead()
    }
    func prepare() async { await computer.prepare() }
    func answer() async -> AssistantAnswer? { await computer.answer() }
    func photograph(longEdge: Int) async throws -> Photograph {
        if let refusal = await refusal() { throw Problem(refusal) }
        await face()?.beforeLooking()
        return try await computer.photograph(longEdge: longEdge)
    }
    func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome {
        if let refusal = await refusal() { return .problem(refusal) }
        return await seen(request, isArranging: command.isArranging) { await computer.perform(command, for: request) }
    }
    func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome {
        if let refusal = await refusal() { return .problem(refusal) }
        return await seen(request, isArranging: action.isArranging) { await computer.perform(action, for: request) }
    }

    private func seen(_ request: UserRequest, isArranging: Bool, _ act: () async -> ActionOutcome) async -> ActionOutcome {
        await face()?.beforeActing(for: request, isArranging: isArranging)
        let outcome = await act()
        var hasWorked = true
        if case .problem = outcome { hasWorked = false }
        await face()?.acted(for: request, hasWorked: hasWorked)
        return outcome
    }
}
