import AppKit
import CryptoKit
import LocalAuthentication
import SamanthaControl
import SamanthaCore
import SamanthaRemote
import SamanthaSession
import SamanthaSpeech
import os

@MainActor
@Observable
final class RemoteService {
    enum Pairing: Equatable {
        case idle
        case password(problem: String?)
        case showing(URL, until: Date)
        case confirming(name: String, code: String)
    }

    static let page = (Bundle.main.object(forInfoDictionaryKey: "SamanthaPage") as? String).flatMap { URL(string: $0) }

    private(set) var pairing = Pairing.idle
    private(set) var devices: [PairedDevice] = []
    private(set) var visitor: UUID?
    private var failure: String?
    private var isNetworkRefused = false

    var problem: String? { failure ?? (isNetworkRefused ? "Devices on the same network can’t connect. Click Allow when macOS asks, or turn on Samantha in System Settings, Privacy & Security, Local Network" : nil) }

    @ObservationIgnored var session: () -> Session? = { nil }
    @ObservationIgnored var status: () -> Session.Status? = { nil }
    @ObservationIgnored var hidden: () -> Set<String> = { [] }
    @ObservationIgnored var turn: (Bool) -> Void = { _ in }
    @ObservationIgnored var unlock: () async -> String? = { nil }
    @ObservationIgnored var showPane: () -> Void = {}
    @ObservationIgnored var phoneChanged: (String?) -> Void = { _ in }
    @ObservationIgnored var settings: @MainActor () async -> [SettingRow] = { [] }
    @ObservationIgnored var edit: (String, [String: String]) -> String? = { _, _ in nil }
    @ObservationIgnored var talks: (Bool) -> Void = { _ in }
    @ObservationIgnored var heard: ([Float], Int) -> Void = { _, _ in }
    @ObservationIgnored var inCharge: (Bool) -> Void = { _ in }
    @ObservationIgnored var notReady: () -> String? = { nil }
    @ObservationIgnored var played: (Int) -> Void = { _ in }
    @ObservationIgnored var unheard: () -> Void = {}

    @ObservationIgnored private var visits: Visits?
    @ObservationIgnored private var mirror = PhoneMirror()
    @ObservationIgnored var helper: Process?
    @ObservationIgnored private var input: FileHandle?
    @ObservationIgnored private let sending = DispatchQueue(label: "samantha.remote.sending")
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var questions: [String: Int] = [:]
    @ObservationIgnored private var changes: [String: Change] = [:]
    @ObservationIgnored private var watching: Task<Void, Never>?
    @ObservationIgnored private var spots: (step: CGRect?, question: CGRect?) = (nil, nil)
    @ObservationIgnored private var sentSettings: [PhoneSetting]?
    @ObservationIgnored private var askedToUnlock: Date?
    @ObservationIgnored private var whyLocked: String?
    @ObservationIgnored private var isUnlocking = false
    @ObservationIgnored private var startedAt = ContinuousClock.now
    @ObservationIgnored private let own: OwnData
    @ObservationIgnored private let sealer: Sealer
    @ObservationIgnored let password: MacPassword
    @ObservationIgnored private let log = Logger.samantha("remote")

    init(_ own: OwnData) {
        let sealer = Sealer(folder: own.folder)
        (self.own, self.sealer, password) = (own, sealer, MacPassword(sealer: sealer, file: own.password))
        devices = signIn()?.devices ?? []
    }

    var isRunning: Bool { helper != nil }

    func start() {
        guard helper == nil else { return }
        guard let signIn = signIn(), let executable = Bundle.main.url(forAuxiliaryExecutable: "samantha-remote"), let script = Self.script() else {
            failure = "Remote isn’t part of this copy of Samantha."
            return
        }
        visits = Visits(signIn: signIn, version: Updates.current, mac: Host.current().localizedName ?? "this Mac")
        visits?.notReady = notReady()
        signal(SIGPIPE, SIG_IGN)
        let process = Process(), toHelper = Pipe(), fromHelper = Pipe()
        process.executableURL = executable
        process.standardInput = toHelper
        process.standardOutput = fromHelper
        process.terminationHandler = { [weak self] _ in Task { @MainActor in self?.ended(process) } }
        do { try process.run() } catch {
            failure = "Remote couldn’t start."
            return
        }
        (helper, input, failure, startedAt) = (process, toHelper.fileHandleForWriting, signIn.unread.map { "Pair your devices again. \($0)" }, .now)
        let reading = fromHelper.fileHandleForReading
        Task.detached { [weak self] in
            for try await line in reading.bytes.lines {
                guard let event = try? JSONDecoder().decode(HelperWire.Event.self, from: Data(line.utf8)) else { continue }
                await self?.received(event)
            }
        }
        send(.init(load: script))
        listen()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                await self?.tick()
            }
        }
        checkNetwork()
        log.notice("Remote started")
    }

    func stop(saying why: String = "Remote was turned off.") {
        disconnect(saying: why)
        send(.init(listen: []))
        ticker?.cancel()
        Task { [helper, input, sending] in
            try? await Task.sleep(for: .seconds(1))
            helper?.terminate()
            sending.async { try? input?.close() }
        }
        (helper, input, ticker, visits, pairing, askedToUnlock) = (nil, nil, nil, nil, .idle, nil)
        questions = [:]
    }

    private func checkNetwork() { Task { isNetworkRefused = await LocalNetwork.isRefused() } }

    static let isSupported = ProcessInfo.processInfo.isOperatingSystemAtLeast(.init(majorVersion: 26, minorVersion: 0, patchVersion: 0))

    static var unavailable: String? {
        if !isSupported { return "Needs macOS 26 or later" }
        return page == nil ? "Not part of this copy of Samantha" : nil
    }

    func turnOn() async {
        guard await Self.ownerConfirms("turn on Remote") else { return }
        askForPassword()
    }

    func turnedOff() {
        stop()
        password.forget()
    }

    func askForPassword() { pairing = .password(problem: nil) }

    func save(_ typed: String) async {
        do { try await password.save(typed) } catch { return pairing = .password(problem: error.explained) }
        pairing = .idle
        guard !isRunning else { return refreshSettings() }
        turn(true)
        if devices.isEmpty { await pairPhone(confirmed: true) }
    }

    func pairPhone(confirmed: Bool = false) async {
        guard visits != nil, let page = Self.page else { return }
        if !confirmed { guard await Self.ownerConfirms("pair a device") else { return } }
        guard let secret = visits?.invite() else { return }
        let until = Date.now + SignIn.invitationLife
        pairing = .showing(URL(string: page.absoluteString + "#pair=" + secret.base64URL) ?? page, until: until)
        listen()
    }

    func cancelPairing() {
        pairing = .idle
        apply(visits?.decline() ?? [])
    }

    func disconnect(saying why: String = "Disconnected at the Mac.") { apply(visits?.disconnect(saying: why) ?? []) }

    func shutOut(saying why: String) {
        whyLocked = why
        apply(visits?.shutOut() ?? [])
    }

    func unlocked() {
        visits?.letIn()
        followLock()
    }

    func confirm(_ yes: Bool) {
        guard case .confirming = pairing else { return }
        apply(yes ? visits?.pair(sealer: sealer) ?? [] : visits?.decline() ?? [])
        pairing = .idle
    }

    func forget(_ device: UUID) {
        if visits != nil { return apply(visits?.forget(device) ?? []) }
        guard var signIn = signIn() else { return }
        signIn.forget(device)
        try? signIn.save(to: own.devices)
        devices = signIn.devices
    }

    func followReadiness() {
        let why = notReady()
        guard visits != nil, visits?.notReady != why else { return }
        visits?.notReady = why
        mirror = PhoneMirror()
        showState()
        if ScreenLock.isLocked { askedToUnlock = nil }
        followLock()
    }

    private func showState() {
        if let why = visits?.notReady { return tell(.init(.state, text: why, name: "thinking", on: false)) }
        if let status = status() { follow(status) }
    }

    func follow(_ status: Session.Status) {
        guard visitor != nil, visits?.notReady == nil else { return }
        let (line, question) = mirror.follow(status)
        if let line { tell(line) }
        for (id, number) in questions where !isAsking(number, status) {
            questions[id] = nil
            apply(visits?.close(id) ?? [])
        }
        if let question { Task { await ask(question.0, question.number) } }
    }

    private func isAsking(_ number: Int, _ status: Session.Status?) -> Bool { status?.question != nil && status?.questions == number }

    func refreshSettings() { Task { await sendSettings() } }

    private func sendSettings() async {
        guard visitor != nil else { return }
        let now = await settings().map(\.shown)
        guard visitor != nil, now != sentSettings else { return }
        send(now)
    }

    private func send(_ settings: [PhoneSetting], problem: String? = nil) {
        sentSettings = settings
        var message = PhoneMessage(.settings, text: problem)
        message.settings = settings
        tell(message)
    }

    func record(_ moment: Moment) {
        guard visitor != nil, let said = PhoneMirror.said(moment) else { return }
        tell(said)
        if moment.kind != .reply { spots.step = nil }
    }

    func acts(at spot: CGRect?, asks: Bool) async {
        guard visitor != nil else { return }
        if asks { spots.question = spot } else { spots.step = spot }
        if watching != nil, !asks { await showScreen(ringing: spot) }
    }

    private func watch(_ on: Bool) {
        watching?.cancel()
        watching = on ? Task { [weak self] in
            while !Task.isCancelled {
                await self?.showChange()
                try? await Task.sleep(for: .seconds(1))
            }
        } : nil
    }

    private func showChange() async {
        guard visits?.awaitsPicture == true, let jpeg = await picture(ringing: spots.step), watching != nil else { return }
        apply(visits?.showChange(jpeg) ?? [])
    }

    static func ownerConfirms(_ reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) == true
    }

    private func signIn() -> SignIn? {
        guard let site = Self.page?.host() else { return nil }
        return SignIn(from: own.devices, origin: "https://\(site)", site: site)
    }

    private static func script() -> String? {
        let files = ["link", "remote-helper"].compactMap { Bundle.main.url(forResource: $0, withExtension: "js", subdirectory: "Remote") }
        let parts = files.compactMap { try? String(contentsOf: $0, encoding: .utf8) }
        return parts.count == 2 ? parts.joined(separator: "\n") : nil
    }

    private func ended(_ process: Process) {
        guard helper === process else { return }
        log.error("Remote's helper stopped")
        let lasted = startedAt.duration(to: .now)
        stop()
        if lasted > .seconds(60) { start() } else { failure = "Remote stopped. Turn it off and on again." }
    }

    private func received(_ event: HelperWire.Event) {
        guard event.quit != true else { return SamanthaApp.quit() }
        apply(visits?.received(event) ?? [])
    }

    private func tick() async {
        let isAtWork = await session()?.isOnTask == true
        apply(visits?.tick(isAtWork: isAtWork) ?? [])
        followReadiness()
        followLock()
        refreshSettings()
        if isNetworkRefused { checkNetwork() }
        if case .showing(_, let until) = pairing, until < .now {
            pairing = .idle
            listen()
        }
    }

    private func listen() { apply([.rooms]) }

    private func send(_ command: HelperWire.Command) {
        guard let input else { return }
        sending.async { HelperWire.line(command).map { try? input.write(contentsOf: $0) } }
    }

    private func apply(_ effects: [Visits.Effect]) {
        for effect in effects {
            if let command = visits?.command(for: effect, sealer: sealer) {
                send(command)
                continue
            }
            switch effect {
            case .save:
                do {
                    try visits?.signIn.save(to: own.devices)
                    failure = nil
                } catch { failure = "Your devices couldn’t be saved: \(error.explained)" }
                devices = visits?.signIn.devices ?? devices
                if let phones = visits?.phones { tell(phones) }
            case .offered(let pending):
                pairing = .confirming(name: pending.name, code: pending.code)
                showPane()
            case .visit(let device):
                visitor = device
                phoneChanged(visits?.signIn.devices.first { $0.id == device }?.name ?? "A device")
                startOver()
                followLock()
                refreshSettings()
                showState()
            case .left(let device):
                guard visitor == device else { continue }
                visitor = nil
                startOver()
                phoneChanged(nil)
                talks(false)
                inCharge(false)
            case .ask(let text): fromPhone(text)
            case .setting(let id, let wanted): Task { await change(id, to: wanted) }
            case .edit(let group, let fields): Task { await change(group, fields) }
            case .answer(let id, let yes, let faceID):
                if let change = changes.removeValue(forKey: id) {
                    Task { await make(yes && faceID ? change : { nil }) }
                    continue
                }
                guard let number = questions.removeValue(forKey: id) else { continue }
                Task { await session()?.answerFromPhone(yes, to: number, faceID: faceID) }
            case .stop: Task { await session()?.stop() }
            case .screen(let on): watch(on)
            case .remoteOff: turn(false)
            case .unlock(let isChecked): Task { await openMac(isChecked) }
            case .talk(let on): on && ScreenLock.isLocked ? askToUnlock() : talks(on)
            case .sound(let rate, let samples): heard(samples, rate)
            case .shutOut: askToUnlock()
            case .leftCharge: inCharge(false)
            case .tookCharge:
                inCharge(true)
                if visitor == nil { return }
            case .failed(let why): failure = why
            case .played(let id): played(id)
            case .unheard: unheard()
            case .send, .picture, .voice, .close, .trust, .rooms, .hear: continue
            }
        }
    }

    private func startOver() {
        watch(false)
        (mirror, sentSettings, askedToUnlock, whyLocked, changes, spots) = (PhoneMirror(), nil, nil, nil, [:], (nil, nil))
    }

    func speak(_ say: SpeechRoute.ToPhone) {
        switch say {
        case .voice(let id, let flac): apply(visits?.voice(id, flac) ?? [.unheard])
        case .failed(let problem): tell(.init(.said, text: problem, name: "step"))
        case .hold(let on): tell(.init(.hold, on: on))
        case .silence: tell(.init(.silence))
        }
    }

    func echo(_ words: String) { tell(.init(.said, text: words, name: "you")) }

    private func tell(_ message: PhoneMessage) { apply(visits?.tell(message) ?? []) }

    private func change(_ id: String, to wanted: String) async {
        let rows = await settings()
        guard let row = rows.first(where: { $0.shown.id == id }), row.shown.group == nil, row.shown.takes(wanted), let set = row.set else { return send(rows.map(\.shown)) }
        var tap = Self.tap(.init("switch", row.shown.label, isWeb: false), in: row.shown.pane)
        if let action = row.shown.action { (tap.target, tap.selection) = (.init("button", action, isWeb: false), .init(wanted)) }
        await decide(tap) { await set(wanted) }
    }

    private func change(_ group: String, _ fields: [String: String]) async {
        let rows = await settings().map(\.shown), own = rows.filter { $0.group == group }
        guard fields.allSatisfy({ label, wanted in own.contains { $0.label == label && $0.takes(wanted) } }) else { return send(rows) }
        await decide(Self.tap(.init("button", "Save", isWeb: false), in: SettingsPane.profiles.rawValue)) { [edit] in edit(group, fields) }
    }

    private typealias Change = @MainActor () async -> String?

    private static func tap(_ control: ActionContext.Target, in pane: String) -> ActionContext {
        var tap = ActionContext(.user, said: "", app: "Samantha")
        (tap.isOwn, tap.window, tap.place, tap.target) = (true, pane, .phone, control)
        return tap
    }

    private func decide(_ tap: ActionContext, _ change: @escaping Change) async {
        let press = Action.press(control: 1)
        switch SafetyGate().decide(press, tap) {
        case .allow: await make(change)
        case .ask(let risk): if let id = ask(Question(about: press, risk, tap), showing: nil) { changes[id] = change }
        case .refuse(let why): send(await settings().map(\.shown), problem: "That can’t be changed here: \(why).")
        }
    }

    private func make(_ change: Change) async {
        let problem = await change()
        send(await settings().map(\.shown), problem: problem)
    }

    func followLock() {
        guard visitor != nil, !isUnlocking else { return }
        if ScreenLock.isLocked {
            if askedToUnlock.map({ Date.now.timeIntervalSince($0) > SignIn.challengeLife * 0.75 }) ?? true { askToUnlock() }
        } else if askedToUnlock != nil {
            (askedToUnlock, whyLocked) = (nil, nil)
            tell(.init(.locked, on: false))
        }
    }

    func askToUnlock(_ problem: String? = nil) {
        askedToUnlock = .now
        if let why = visits?.notReady { return tell(.init(.locked, text: why, on: true)) }
        func explained(_ next: String) -> String { problem ?? [whyLocked, next].compactMap { $0 }.joined(separator: " ") }
        guard password.isSaved else { return tell(.init(.locked, text: explained(MacPassword.Problem.notSaved.explained), on: true)) }
        apply(visits?.askToUnlock(explained("\(status()?.profile.name ?? "Samantha") can unlock it and work on it.")) ?? [])
    }

    private func openMac(_ isChecked: Bool) async {
        guard !isUnlocking else { return }
        guard isChecked else { return askToUnlock("Your device couldn’t be checked. Try again.") }
        (isUnlocking, whyLocked) = (true, nil)
        let problem = await unlock()
        isUnlocking = false
        if let problem, visitor != nil, ScreenLock.isLocked { askToUnlock(whyLocked == nil ? problem : nil) } else { followLock() }
    }

    func summary(isOn: Bool, _ name: String) -> String {
        if let unavailable = Self.unavailable { return unavailable }
        if let problem, isOn { return problem }
        if !isOn { return "Talk to \(name) from another device’s browser. Off until you turn it on" }
        return devices.isEmpty ? "Pair a device to reach this Mac" : "Ready. Your paired devices can reach this Mac"
    }

    private func fromPhone(_ text: String) {
        guard !ScreenLock.isLocked else { return askToUnlock() }
        Task { await session()?.fromPhone(text) }
    }

    private func picture(ringing spot: CGRect?) async -> Data? {
        guard await !Permission.allowed(checking: [.screenRecording]).isEmpty, !ScreenLock.isLocked else { return nil }
        let accent = Accent(status()?.profile.accentColor ?? "")
        return try? await ScreenCapture.picture(hidden: hidden(), ringing: spot, in: CGColor(srgbRed: accent.red, green: accent.green, blue: accent.blue, alpha: 1))
    }

    @discardableResult
    private func showScreen(ringing spot: CGRect?) async -> Data? {
        guard let jpeg = await picture(ringing: spot) else { return nil }
        apply(visits?.show(jpeg) ?? [])
        return jpeg
    }

    private func ask(_ question: Question, _ number: Int) async {
        let spot = spots.question
        spots.question = nil
        let jpeg = await showScreen(ringing: spot)
        if isAsking(number, status()), let id = ask(question, showing: jpeg) { questions[id] = number }
    }

    private func ask(_ question: Question, showing jpeg: Data?) -> String? {
        let words = [question.text, question.detail ?? "", question.no, question.yes].joined(separator: "\n")
        let step = Data(SHA256.hash(data: Data(words.utf8) + (jpeg ?? Data())))
        let id = UUID().uuidString
        guard let effects = visits?.ask(question.text, detail: question.detail, choices: (question.no, question.yes), about: step, faceID: question.needsFaceID, id: id), visitor != nil else { return nil }
        apply(effects)
        return id
    }
}
