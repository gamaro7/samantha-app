import AppKit
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaSpeech
import Synchronization

/// Connects the microphone, her ears, the conversation, her voice and the screen.
@MainActor
@Observable
public final class AppModel {
    enum Problem: Equatable {
        case microphoneRefused, noMicrophone, shortcutTaken, oldSamantha
        case downloadStopped, downloadDamaged, diskFull(gigabytes: Int), notStarted

        /// She can't work at all until this is solved.
        var stopsHer: Bool {
            switch self {
            case .downloadStopped, .downloadDamaged, .diskFull, .notStarted: true
            case .microphoneRefused, .noMicrophone, .shortcutTaken, .oldSamantha: false
            }
        }
    }

    /// Her ears, voice and conversation, once the models are loaded.
    private struct Parts {
        let session: Session
        let listener: Listener
        let speaker: Speaker
    }

    /// How loud the microphone is now. Read while drawing, so it isn't observed.
    final class Meter: Sendable {
        private let value = Mutex(0.0)
        /// Falls slowly, so the line doesn't flicker.
        var level: Double { value.withLock { $0 } }
        func add(_ level: Double) { value.withLock { $0 = max(level, $0 * 0.85) } }
    }

    let profiles: [Profile]
    private(set) var status: Session.Status
    var problem: Problem?
    private(set) var isTyping = false
    private(set) var download: ModelStore.Progress?
    /// Something worth a few seconds.
    private var brief: Pill?
    /// She has been thinking for 8 seconds.
    private var isSlow = false

    @ObservationIgnored let meter = Meter()
    @ObservationIgnored private let audio = AudioEngine()
    private var parts: Parts?
    @ObservationIgnored private var isPreparing = false
    @ObservationIgnored private var microphoneName: String?
    @ObservationIgnored private var isMicrophoneStale = false
    @ObservationIgnored private var isUpdatingMicrophone = false
    @ObservationIgnored private var isMicrophoneOn = false
    @ObservationIgnored private var briefTimer: Task<Void, Never>?
    @ObservationIgnored private var slowTimer: Task<Void, Never>?
    @ObservationIgnored private var hasWarnedAboutOld = false

    public init(_ store: ProfileStore) {
        profiles = store.profiles
        let saved = UserDefaults.standard.string(forKey: "profile") ?? ProfileStore.standard
        status = Session.Status(profile: store[saved] ?? store.profiles[0])
    }

    private var wantsMicrophone: Bool {
        get { !UserDefaults.standard.bool(forKey: "muted") }
        set { UserDefaults.standard.set(!newValue, forKey: "muted") }
    }

    // MARK: - Starting

    func start() {
        Task { await prepare() }
        Task { for await change in audio.changes { await changed(change) } }
    }

    /// Downloads what is missing and loads the models. After a failure, `deep` also replaces damaged files.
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
        // macOS prepares new models for this Mac once, which takes a while.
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
        let profiles = profiles
        async let ears = Listener.load { Session.isComplete($0, profiles: profiles) }
        // Without her own voice she uses the one built into macOS.
        async let kokoro = try? KokoroVoice.load(voices: Set(profiles.map(\.voice)))
        let listener = try await ears
        let speaker = Speaker(output: audio, voice: await kokoro)
        let session = Session(
            profiles: profiles, active: status.profile, brain: ClaudeBrain(), voice: speaker, ears: listener,
            place: { await MainActor.run { Snapshot(app: NSWorkspace.shared.frontmostApplication?.localizedName ?? "", window: "").place } },
            perform: { _, _ in .problem("I can't control apps yet.") })
        parts = Parts(session: session, listener: listener, speaker: speaker)

        Task { for await update in session.updates { received(update) } }
        Task.detached { for await event in listener.events { await session.heard(event) } }
        Task.detached { for await event in speaker.events { await session.voice(event) } }
        Task.detached(priority: .high) { [audio, meter] in
            for await frame in audio.frames {
                meter.add(Double(frame.level))
                try? await listener.hear(frame)
            }
        }
    }

    private func received(_ update: Session.Update) {
        switch update {
        case .chime(let chime): NSSound(named: chime.sound)?.play()
        case .status(let new):
            let old = status
            status = new
            if new.profile != old.profile { UserDefaults.standard.set(new.profile.id, forKey: "profile") }
            if new.state != .asleep, old.state == .asleep { warnAboutOldSamantha() }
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

    private func warnAboutOldSamantha() {
        guard !hasWarnedAboutOld else { return }
        Task {
            guard await Task.detached(operation: { OldSamantha.isListening() }).value, !hasWarnedAboutOld else { return }
            (hasWarnedAboutOld, problem) = (true, .oldSamantha)
        }
    }

    // MARK: - The microphone

    func setMuted(_ muted: Bool) {
        wantsMicrophone = !muted
        Task {
            await updateMicrophone()
            if muted { show(Pill(.muted, "Microphone off", button: .unmute), for: .seconds(3)) } else { hideBrief() }
        }
    }

    /// Turns the microphone on or off, as the user wants it. One at a time, and what the user wants is read again
    /// before it ends, so a press on Mute always wins.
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
            // She can answer typed requests while macOS is still asking.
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
                // Her voice still works without it.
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

    // MARK: - What the user does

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
        Task {
            // Permission may have been given or taken away since the last time.
            if wantsMicrophone, AudioEngine.isMicrophoneAllowed != isMicrophoneOn { await updateMicrophone() }
            if !isMicrophoneOn {
                await session.stop()
                if problem == nil { show(Pill(.muted, "Microphone off", button: .unmute), for: .seconds(3)) }
            } else {
                await session.listen()
            }
        }
    }

    /// Nil when the user closed the field without sending.
    func type(_ text: String?) {
        isTyping = false
        guard let text, let session = parts?.session else { return }
        // It would cover the answer.
        problem = nil
        Task { await session.typed(text) }
    }

    func answer(_ yes: Bool) {
        if let session = parts?.session { Task { await session.answer(yes) } }
    }

    func use(_ id: String) {
        if let session = parts?.session { Task { await session.use(id) } } else if let profile = profiles.first(where: { $0.id == id }) {
            status.profile = profile
            UserDefaults.standard.set(id, forKey: "profile")
        }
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
        case .dismiss: if problem != nil { problem = nil } else { Task { await session?.dismiss() } }
        case .unmute: setMuted(false)
        case .retry:
            let deep = problem == .downloadDamaged || problem == .notStarted
            Task { await prepare(deep: deep) }
        case .openSettings:
            problem = nil
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
        }
    }

    // MARK: - What is shown

    /// Nil keeps it until `hideBrief`.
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
        if status.state == .needsYou, let question = status.question { return Pill(asking: question) }
        let isBusy = status.state == .thinking || status.state == .speaking
        if let problem, !isBusy { return problem.pill }
        if let download {
            let done = download.done / 1_000_000, total = download.total / 1_000_000
            return Pill(
                .acting, "Downloading my ears and voice", detail: "\(done) of \(total) MB, once only",
                fraction: Double(download.done) / Double(max(download.total, 1)))
        }
        if let notice = status.notice { return Pill(.problem, notice, button: .dismiss) }
        if let brief, !isBusy { return brief }
        return switch status.state {
        case .asleep: nil
        case .listening, .needsYou: Pill(hearing: status.heard)
        case .thinking: Pill(.thinking, isSlow ? "Still waiting" : "Thinking", button: .stop)
        case .speaking: Pill(.speaking, status.saying, button: .skip)
        }
    }

    /// For the menu.
    var doing: String {
        let name = status.profile.name
        if parts == nil { return "\(name) is getting ready" }
        return switch status.state {
        case .asleep: "\(name) is asleep"
        case .listening: "\(name) is listening"
        case .thinking: "\(name) is thinking"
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
        case .shortcutTaken: Pill(.problem, "Another app uses ⌃⌥Space. Use my name or the menu bar instead.", button: .dismiss)
        case .oldSamantha: Pill(.problem, "The old Samantha is listening too. Quit it, or you'll get two answers.", button: .dismiss)
        case .downloadStopped: Pill(.problem, "The download stopped. Check the internet and try again.", button: .retry)
        case .downloadDamaged: Pill(.problem, "A downloaded file is damaged. Try again to replace it.", button: .retry)
        case .diskFull(let gigabytes): Pill(.problem, "I need \(gigabytes) GB of free space for my ears and voice.", button: .retry)
        case .notStarted: Pill(.problem, "My ears didn't start. Try again to check their files.", button: .retry)
        }
    }
}

extension Session.Chime {
    /// Sounds that come with macOS.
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
