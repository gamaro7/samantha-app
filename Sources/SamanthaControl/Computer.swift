import AppKit
import SamanthaCore

public actor Computer: Hands {
    struct Request: Sendable {
        let origin: ActionContext.Origin
        let words: UserRequest
        var hasBegun = false
        var said: String { words.order }
    }

    struct Shown: Sendable {
        let app: App
        let reading: Reading
        var order: [Int]

        var focus: AXElement? { reading.tree.focused.map { reading.elements[$0] } }
    }

    struct Aim: Sendable {
        var action: Action
        var app: App
        var window: AXElement?
        var context: ActionContext
        var element: AXElement?
        var point: CGPoint?
        var landing: String?
        var end: CGPoint?
        var selection: [AXElement] = []
        var scrollers: [Scroller] = []

        var isInAddressBar: Bool { (context.target ?? context.focus).map(context.isAddressBar) == true }

        func name(or fallback: String) -> String { context.target.flatMap { $0.label.isEmpty ? nil : "“\($0.label)”" } ?? fallback }

        func isSame(as other: Aim, for risk: Risk? = nil) -> Bool {
            let followsTheCursor = element == nil || risk == .send || risk?.needsHand == true
            func close(_ context: ActionContext) -> ActionContext {
                var context = context
                if !followsTheCursor { context.focus = nil }
                for part in [\ActionContext.target, \.focus, \.destination, \.defaultButton] {
                    guard var target = context[keyPath: part] else { continue }
                    (target.nearby, target.further, target.isCut) = ("", "", false)
                    if target.role == Snapshot.page { target.label = "" }
                    if target.role == "slider" { target.value = nil }
                    context[keyPath: part] = target
                }
                (context.window, context.address) = ("", nil)
                return context
            }
            return app.pid == other.app.pid && window == other.window && action == other.action && element == other.element && selection == other.selection
                && close(context) == close(other.context)
        }
    }

    struct KeptYes: Sendable {
        private let asked: Aim, risk: Risk, request: UUID

        init?(to asked: Aim, _ risk: Risk, _ request: UUID) {
            guard !risk.needsHand, risk != .command else { return nil }
            (self.asked, self.risk, self.request) = (asked, risk, request)
        }

        func covers(_ aim: Aim, _ risk: Risk, _ request: UUID) -> Bool {
            var same = aim
            if aim.element != nil, aim.action.isOnlyRenumbered(from: asked.action) { same.action = asked.action }
            return request == self.request && risk == self.risk && aim.context.address == asked.context.address && same.isSame(as: asked, for: risk)
        }
    }

    public enum Mark: Equatable, Sendable {
        case number(Int, CGRect)
        case target(CGRect)
        case circle(CGPoint, radius: CGFloat)
        case arrow(CGPoint, CGPoint)
    }

    var gate = SafetyGate()
    let fingers = Fingers()
    private(set) var shown: Shown? { didSet { isShownOld = false } }
    private var found: [AXElement] = []
    private var given: [Int: AXElement] = [:]
    private var sent: (request: UUID, conversations: Set<String>)?
    private var copied: UUID?
    private var keptYes: KeptYes?
    private var went: Typing?
    var unseen: Typing?
    private var picture: ScreenMap?
    private var early: (app: App, at: ContinuousClock.Instant, reading: Task<Shown?, Never>)?
    private var isShownEarly = false
    var watch: AnswerWatch?
    var expected: Expected?, isShownOld = false
    let isAssistant: @Sendable (String) -> Bool
    private let draw: @Sendable ([Mark]) async -> Void
    private let acts: @Sendable (_ spot: CGRect?, _ asks: Bool) async -> Void
    private let showSettings: @Sendable (SettingsPane?) async -> Void
    private let cover: @Sendable () async throws -> Void, lock: @Sendable () async throws -> Void
    private var numbers: [Mark] = [], lesson: [Mark] = [], target: Mark?
    private var hasNumbers = false
    private var slidingWays: [SlideWay]?
    private var lessonID: UUID?
    private var typed: Typed?
    private static let unlockTries = 3
    static let arrival = 2_000, notSeen = "I typed it, but I can't see it in the box yet. Look again before typing it once more."
    private static let fieldRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]
    private var lessonTimer: Task<Void, Never>?, targetTimer: Task<Void, Never>?

    public init(
        isAssistant: @escaping @Sendable (String) -> Bool = Assistant.isApp, draw: @escaping @Sendable ([Mark]) async -> Void = { _ in },
        acts: @escaping @Sendable (_ spot: CGRect?, _ asks: Bool) async -> Void = { _, _ in },
        showSettings: @escaping @Sendable (SettingsPane?) async -> Void = { _ in },
        cover: @escaping @Sendable () async throws -> Void = { throw Problem("This program has no cover.") },
        lock: @escaping @Sendable () async throws -> Void = { throw Problem("This program doesn’t lock this Mac.") }
    ) {
        (self.isAssistant, self.draw, self.acts, self.showSettings, self.cover, self.lock) = (isAssistant, draw, acts, showSettings, cover, lock)
    }

    public func use(_ rules: ControlRules) { gate.rules = rules }

    package func slide(by ways: [SlideWay]?) { slidingWays = ways }

    private static let notAllowed = "I need \(AccessibilityAccess.name) in System Settings before I can press or type."

    public func place() async -> String {
        guard let app = await Desktop.front else { return Snapshot(app: "", window: "").place }
        return Snapshot(app: app.name, window: AccessibilityAccess.isAllowed && !isNeverSeen(app) ? window(of: app)?.label ?? "" : "").place
    }

    public func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome {
        guard AccessibilityAccess.isAllowed else { return .problem(Self.notAllowed) }
        await endLesson()
        var command = command
        if case .click(.number(let number), let kind) = command, !hasNumbers { command = .click(.label("\(number)"), kind) }
        if case .fullScreen(let isFilm) = command, let player = await player(isElsewhere: isFilm) { command = .arrange(app: player, .fullScreen) }
        do {
            if command.needsControls, !command.isByNumber {
                try await look(within: .seconds(10))
                if isShownEarly, !canDo(command) { try await look() }
            }
            let screen = try await screen(for: command)
            switch command.plan(on: screen) {
            case .problem(let problem): return .problem(problem)
            case .numbers(let isOn): return await showNumbers(isOn)
            case .act(let actions):
                let outcome = await run(actions[...], Request(origin: command.origin, words: request))
                if hasNumbers { await showNumbers(false) }
                return outcome
            }
        } catch let lost as AppLost { return .lost(lost.text) } catch is CancellationError { return .stopped(isBegun: false) } catch { return .problem(Self.describe(error)) }
    }

    private func player(isElsewhere: Bool) async -> String? {
        let front = NSWorkspace.shared.frontmostApplication
        guard let player = await ShownWindow.playing(front: front, neverSeen: gate.rules.neverSeen)?.app, isElsewhere || player == front else { return nil }
        return await Desktop.app(player).name
    }

    public func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome { await perform([action], for: request) }

    public func perform(_ actions: [Action], for request: UserRequest) async -> ActionOutcome {
        guard AccessibilityAccess.isAllowed else { return .problem(Self.notAllowed) }
        if lessonID != request.id { await endLesson() }
        return await run(actions[...], Request(origin: .ai, words: request))
    }

    package func perform(chosenByHand action: Action) async -> ActionOutcome {
        guard AccessibilityAccess.isAllowed else { return .problem(Self.notAllowed) }
        return await run([action], Request(origin: .user, words: UserRequest("")))
    }

    public func unlock(_ password: String, isCheckedByFaceID: Bool) async -> ActionOutcome {
        guard AccessibilityAccess.isAllowed else { return .problem(Self.notAllowed) }
        var context = ActionContext(.user, said: "", app: "")
        (context.place, context.isCheckedByFaceID) = (.phone, isCheckedByFaceID)
        for _ in 1...Self.unlockTries where !Task.isCancelled {
            context.isLocked = ScreenLock.isLocked
            if case .refuse(let why) = gate.decide(.unlock, context) { return .problem("I can’t: \(why).") }
            await ScreenLock.wake()
            await emptyThePasswordField()
            await fingers.type(password) { ScreenLock.isLocked }
            guard !Task.isCancelled else {
                await Task { await emptyThePasswordField() }.value
                break
            }
            if ScreenLock.isLocked { await fingers.press(36, []) }
            if await Task(operation: { await ScreenLock.opens(within: .seconds(4)) }).value { return .done }
        }
        if Task.isCancelled { return .problem("The device left before this Mac was unlocked.") }
        return .problem("The lock screen didn’t take the password. Unlock this Mac at its keyboard.")
    }

    private func emptyThePasswordField() async {
        guard ScreenLock.isLocked else { return }
        Modifiers.release()
        if let (all, flags) = await Keyboard.current()?.key(KeyCombo([.cmd], "a")) { await fingers.press(all, flags) }
        await fingers.press(51, [])
    }

    private func screen(for command: InstantCommand) async throws -> Snapshot {
        guard command.needsControls, let shown else { return Snapshot(app: command.protects ? "" : try await frontApp().name, window: "") }
        return snapshot(of: shown)
    }

    @discardableResult
    private func showNumbers(_ isOn: Bool) async -> ActionOutcome {
        hasNumbers = isOn
        numbers = []
        guard isOn, let shown else { await drawAll(); return .done }
        let tree = shown.reading.tree
        numbers = shown.order.enumerated().filter { tree.role($1) != Snapshot.page }.map { .number($0 + 1, tree.nodes[$1].frame) }
        await drawAll()
        return shown.order.isEmpty ? .problem("I can't see any controls in \(shown.app.name).") : .done
    }

    private func drawAll() async { await draw(numbers + lesson + (target.map { [$0] } ?? [])) }

    private func teach(_ mark: Mark, _ request: Request) async {
        (lesson, lessonID) = (lesson + [mark], request.words.id)
        lessonTimer?.cancel()
        lessonTimer = Task {
            try? await Task.sleep(for: .seconds(45))
            if !Task.isCancelled { await endLesson() }
        }
        await drawAll()
    }

    private func endLesson() async {
        lessonTimer?.cancel()
        lessonID = nil
        guard !lesson.isEmpty else { return }
        lesson = []
        await drawAll()
    }

    private static func spot(_ element: AXElement?, _ point: CGPoint?) -> CGRect? {
        let frame = point.map { CGRect(x: $0.x - 14, y: $0.y - 14, width: 28, height: 28) } ?? element?.frame
        return frame.flatMap { $0.width < 1_200 || $0.height < 400 ? $0 : nil }
    }

    private func tellWhere(_ aim: Aim, _ request: Request, asks: Bool) async {
        let isAway = request.words.place == .phone
        guard asks || isAway else { return }
        await acts(await spotInView(aim, scrolls: asks && isAway), asks)
    }

    private func spotInView(_ aim: Aim, scrolls: Bool) async -> CGRect? {
        if case .menu = aim.action { return nil }
        let button = aim.context.defaultButton.flatMap { _ in aim.window?.element(kAXDefaultButtonAttribute) }
        guard aim.point == nil, let element = button ?? aim.element else { return Self.spot(nil, aim.point) }
        let seen = scrolls ? try? await reachable(element, aim, among: { Self.places(on: element) }) : try? await visible(element, aim, among: Self.places(on: element))
        return seen == nil ? nil : Self.spot(element, nil)
    }

    private func show(_ aim: Aim) async throws {
        guard gate.rules.isSlow, let frame = Self.spot(aim.element, aim.point) else { return }
        targetTimer?.cancel()
        target = .target(frame)
        await drawAll()
        targetTimer = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            target = nil
            await drawAll()
        }
        try await Task.sleep(for: .milliseconds(400))
    }

    static func neverLooked(_ app: App) -> Problem { Problem("\(app.name) is an app I never look at.") }

    func isNeverSeen(_ app: App) -> Bool {
        ScreenCapture.isSecret(app.bundle, gate.rules.neverSeen)
    }

    @discardableResult
    public func look() async throws -> Snapshot {
        early = nil
        return try await look(within: .zero)
    }

    public func lookAhead() async throws -> Snapshot { try await look(within: .milliseconds(1_200)) }

    public func forget() {
        early?.reading.cancel()
        (early, picture) = (nil, nil)
    }

    public func prepare() async {
        guard AccessibilityAccess.isAllowed, let app = await Desktop.front, !isNeverSeen(app), !hasNumbers else { return }
        if let early, early.app == app, .now - early.at < .milliseconds(300) { return }
        early?.reading.cancel()
        early = (app, .now, Task.detached { try? await Self.read(app) })
    }

    private func canDo(_ command: InstantCommand) -> Bool {
        guard let shown, case .act(let actions) = command.plan(on: snapshot(of: shown)) else { return false }
        return actions.allSatisfy { action in action.control.map { (try? control($0)) != nil } ?? true }
    }

    @discardableResult
    private func look(within age: Duration) async throws -> Snapshot {
        let app = try await frontApp(), early = early
        self.early = nil
        guard !Desktop.isMacPrompt(app.pid) else { throw Self.yoursToAnswer }
        guard !isNeverSeen(app) else {
            shown = nil
            throw Self.neverLooked(app)
        }
        var shown: Shown?
        if let early, early.app == app, .now - early.at < age, case let reading = early.reading,
            let found = await withTaskCancellationHandler(operation: { await reading.value }, onCancel: { reading.cancel() }),
            found.reading.window == window(of: app), found.reading.tree.nodes.first?.title == found.reading.window?.string(kAXTitleAttribute) ?? "" { shown = found }
        try Task.checkCancellation()
        isShownEarly = shown != nil
        if shown == nil {
            do { shown = try await Self.read(app) } catch {
                if let lost = await lost(app) { throw AppLost(lost) }
                throw error
            }
        }
        if self.shown?.app.pid != shown!.app.pid || self.shown?.reading.window != shown!.reading.window { given = [:] }
        if let kept = Self.keeping(found, from: self.shown, in: shown!) { self.shown = kept } else { (self.shown, found) = (shown, []) }
        if hasNumbers { await showNumbers(true) }
        var seen = snapshot(of: shown!)
        seen.isMacAsking = Desktop.isMacAsking
        if let number = seen.focused { given[number] = shown!.reading.elements[shown!.order[number - 1]] }
        return seen
    }

    private static func read(_ app: App) async throws -> Shown {
        let element = app.element
        guard let window = element.element(kAXFocusedWindowAttribute) ?? element.element(kAXMainWindowAttribute) else {
            throw Problem("\(app.name) has no open window.")
        }
        let focus = element.element(kAXFocusedUIElementAttribute)
        var reading = Reading.window(window, focus: focus)
        if app.engine != nil, !reading.tree.hasPage {
            wake(app)
            for _ in 0..<12 where !reading.tree.hasPage {
                try await Task.sleep(for: .milliseconds(120))
                reading = Reading.window(window, focus: focus)
            }
        }
        let area = reading.tree.nodes.first?.frame ?? .infinite
        return Shown(app: app, reading: reading, order: reading.tree.snapshot(app: app.name, window: "", area: area).order)
    }

    public func photograph(longEdge: Int) async throws -> Photograph {
        picture = nil
        let app = try await frontApp()
        let taken = try await ScreenCapture.take(showing: window(of: app)?.frame ?? .zero, longEdge: longEdge, hidden: gate.rules.neverSeen)
        picture = taken.map
        return Photograph(jpeg: taken.jpeg, width: taken.map.width, height: taken.map.height)
    }

    package func measure() async throws -> ScreenMap {
        guard let display = await Desktop.display(showing: window(of: try await frontApp())?.frame ?? .zero) else { throw Problem("I can't find a display.") }
        let map = ScreenMap.picture(of: display.frame, scale: display.scale)
        picture = map
        return map
    }

    private func place(_ x: Int, _ y: Int) throws -> CGPoint {
        guard let picture else { throw Problem("I haven't looked at the screen yet.") }
        guard let point = picture.point(x: x, y: y) else { throw Problem("That position isn't in the picture.") }
        return point
    }

    private func snapshot(of shown: Shown) -> Snapshot {
        let window = shown.reading.tree.nodes.first
        return shown.reading.tree.snapshot(app: shown.app.name, window: window?.title ?? "", area: window?.frame ?? .infinite, map: picture).snapshot
    }

    @discardableResult
    static func wake(_ app: App) -> Bool {
        guard let engine = app.engine else { return false }
        let name = engine == .electron ? "AXManualAccessibility" : "AXEnhancedUserInterface", wasAwake = app.element.bool(name) == true
        if !wasAwake { app.element.set(name, kCFBooleanTrue) }
        return !wasAwake
    }

    package static func wake(_ pid: pid_t) async { if let app = await Desktop.app(pid) { wake(app) } }

    func frontApp() async throws -> App {
        guard let app = await Desktop.front else { throw Problem("No app is in front.") }
        return app
    }

    private func keyboardApp() async throws -> App {
        for _ in 0..<20 {
            let focused = AXElement.system.element(kAXFocusedApplicationAttribute)
            if let pid = focused?.pid {
                let isHerWindow = focused?.element(kAXFocusedWindowAttribute)?.subrole == kAXStandardWindowSubrole as String
                if pid != getpid() || isHerWindow, let app = await Desktop.app(pid) { return app }
            } else if let app = await Desktop.front { return app }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw Problem("My own panel is in the way.")
    }

    package static func describe(_ error: any Error) -> String { (error as? Problem)?.text ?? "That didn't work." }

    func run(_ actions: ArraySlice<Action>, _ request: Request) async -> ActionOutcome {
        var rest = actions, moves = 0, request = request
        while let action = rest.popFirst() {
            do {
                try Task.checkCancellation()
                var aim = try await aim(action, request)
                switch decide(&aim, request) {
                case .allow:
                    if let told = try await told(carryingOut: aim, request) { return told }
                    request.hasBegun = true
                case .refuse(let why): return .problem("I can't do that: \(why).")
                case .ask(let risk):
                    let isAllowed = keptYes?.covers(aim, risk, request.words.id) == true
                    keptYes = nil
                    if isAllowed { return await goOn(aim, risk, rest, request, isKept: true) }
                    if risk == .erase { noteSelection(pressing: &aim) }
                    await tellWhere(aim, request, asks: true)
                    let (asked, rest, request) = (aim, rest, request)
                    return .question(Question(about: aim.action, risk, aim.context)) { await self.goOn(asked, risk, rest, request) }
                }
            } catch is CancellationError { return .stopped(isBegun: request.hasBegun) } catch let problem as Problem where problem == .moved && moves < 3 {
                moves += 1
                rest = [action] + rest
            } catch { return await failed(error, action) }
        }
        return .done
    }

    private func failed(_ error: any Error, _ action: Action) async -> ActionOutcome {
        if let done = error as? DoneBefore { return .doneBefore(done.text) }
        let app: App? = switch action {
        case .write(let name, _, _), .window(let name, _): await Desktop.running(named: name)
        default: if action.control == nil { await Desktop.front } else { shown?.app }
        }
        if let app, let lost = await lost(app) { return .lost(lost) }
        return Problem(Self.describe(error), hint: (error as? Problem)?.hint ?? "").explained(by: Self.greyedOut(action, given, in: shown)).outcome
    }

    static func isRunning(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 || errno == EPERM }

    private func lost(_ app: App) async -> String? {
        let end = ContinuousClock.now + .seconds(3)
        repeat {
            guard Self.isRunning(app.pid) else { return "\(app.name) was closed." }
            if app.element.answers { return nil }
            try? await Task.sleep(for: .milliseconds(200))
        } while .now < end && !Task.isCancelled
        return "\(app.name) isn’t responding."
    }

    private func goOn(_ asked: Aim, _ risk: Risk, _ rest: ArraySlice<Action>, _ request: Request, isKept: Bool = false) async -> ActionOutcome {
        func leave() -> ActionOutcome {
            keptYes = isKept ? nil : KeptYes(to: asked, risk, request.words.id)
            return .problem("The screen changed while I was asking, so I left it.")
        }
        do {
            var aim = try await aim(asked.action, request, at: asked.point)
            if risk == .erase { noteSelection(pressing: &aim) }
            if asked.context.recipients != aim.context.recipients { aim.context.recipients = recipients(aim) }
            aim.context.sentBefore = isSentBefore(aim.context, request)
            aim.context.hasCopied = copied == request.words.id
            guard aim.isSame(as: asked, for: risk), [.allow, .ask(risk)].contains(gate.decide(aim.action, aim.context)) else { return leave() }
            if let told = try await told(carryingOut: aim, request) { return told }
        } catch is CancellationError { return .stopped(isBegun: request.hasBegun) } catch let problem as Problem where problem == .moved { return leave() } catch { return await failed(error, asked.action) }
        var request = request
        request.hasBegun = true
        return await run(rest, request)
    }

    private func decide(_ aim: inout Aim, _ request: Request) -> Decision {
        let hasRecipients = if case .write = aim.action { true } else { false }
        if !hasRecipients, aim.context.terminalProgram == nil, gate.sends(aim.action, aim.context) { aim.context.recipients = recipients(aim) }
        aim.context.sentBefore = isSentBefore(aim.context, request)
        aim.context.hasCopied = copied == request.words.id
        return gate.decide(aim.action, aim.context)
    }

    private func isSentBefore(_ context: ActionContext, _ request: Request) -> Bool {
        sent.map { $0.request == request.words.id && $0.conversations.contains(context.conversation) } ?? false
    }

    func recipients(_ aim: Aim) -> [String] {
        guard let window = aim.window ?? window(of: aim.app) else { return [] }
        return people(Reading.window(window, focus: nil), in: aim.app)
    }

    func people(_ reading: Reading, in app: App) -> [String] {
        let title = reading.window?.label ?? ""
        let found = ActionContext(.ai, said: "", app: app.name, isBrowser: app.isBrowser, window: title, page: nil, tree: reading.tree).recipients
        return reading.isWhole || reading.tree.addressees.isEmpty && !found.isEmpty ? found : found + [ActionContext.unreadable]
    }

    func window(of app: App) -> AXElement? {
        let element = app.element
        return element.element(kAXFocusedWindowAttribute) ?? element.element(kAXMainWindowAttribute) ?? element.elements(kAXWindowsAttribute).first
    }

    public func answer() async -> AssistantAnswer? {
        guard let watch else { return nil }
        let reading = Task.detached { await watch.answer() }
        let text = await withTaskCancellationHandler { await reading.value } onCancel: { reading.cancel() }
        guard self.watch?.id == watch.id else { return nil }
        self.watch = nil
        return text.map { AssistantAnswer(name: watch.name, text: $0) }
    }

    func aim(_ action: Action, _ request: Request, at point: CGPoint? = nil) async throws -> Aim {
        if request.origin == .ai, let number = action.control, var shown, !Self.isGiven(number, given, in: shown) {
            guard let now = Self.renumber(number, &given, &found, in: &shown) else { throw Problem.noNumber(number) }
            self.shown = shown
            throw Problem.renumbered(number, shown.reading.tree.label(shown.order[now - 1]), now: now)
        }
        var aim: Aim
        do { aim = try await locate(action, request, at: point) } catch where action.touchesTheAppInFront && Desktop.isMacAsking { throw Self.yoursToAnswer }
        aim.context.isMacPrompt = aim.action.touchesTheAppInFront && Desktop.isMacAsking
        try allow(action, request, in: aim.app)
        return aim
    }

    private static let yoursToAnswer = Problem(SafetyGate.yoursToAnswer + ".")

    private func allow(_ action: Action, _ request: Request, in app: App) throws {
        guard Self.mayAct(action, from: request.origin, inHiddenApp: isNeverSeen(app)) else { throw Self.neverLooked(app) }
    }

    static func mayAct(_ action: Action, from origin: ActionContext.Origin, inHiddenApp isHidden: Bool) -> Bool {
        guard isHidden, origin == .ai else { return true }
        switch action {
        case .open, .settings, .cover, .lock, .wait, .window: return true
        default: return false
        }
    }

    private func locate(_ action: Action, _ request: Request, at point: CGPoint?) async throws -> Aim {
        switch action {
        case .press(let number?, let kind):
            let (app, element, around) = try control(number)
            return try aimed(action, at: element, in: app, request, isDouble: kind == .double, around: around)
        case .press(nil, let kind):
            let place: CGPoint
            if let point { place = point } else { place = await Desktop.pointer }
            let (app, element) = try await under(place)
            return try aimed(action, at: element, in: app, request, isDouble: kind == .double, point: place)
        case .type(let number?, _):
            let (app, element, around) = try control(number)
            var aim = try aimed(action, at: element, in: app, request, around: around)
            aim.context.terminalProgram = terminalProgram(app, aim.context.target, aim.window)
            try Self.mayType(into: aim.context, number: number)
            return aim
        case .read(let number):
            let (app, element, around) = try control(number)
            return try aimed(action, at: element, in: app, request, around: around)
        case .slide(let number, _):
            let (app, element, around) = try control(number)
            let aim = try aimed(action, at: element, in: app, request, around: around)
            guard aim.context.target?.role == "slider" else { throw Problem.notASlider(number) }
            return aim
        case .type(nil, _):
            for _ in 0..<8 {
                var aim = try await focused(action, request)
                aim.context.target = aim.context.focus
                if aim.context.target?.isText == true { return aim }
                try await Task.sleep(for: .milliseconds(125))
            }
            throw Problem("No box to type in has the cursor, so I typed nothing.")
        case .key, .copy, .paste: return try await focused(action, request)
        case .select(let number, let option):
            let (app, element, around) = try control(number)
            var aim = try aimed(action, at: element, in: app, request, around: around)
            guard let list = aim.context.target, ["pop-up button", "menu button"].contains(list.role),
                [.allow, .ask(.anything)].contains(gate.decide(.press(control: number), aim.context))
            else {
                throw Problem.notAList(number, aim.context.target?.label ?? "")
            }
            let found = try await choice(option, in: element)
            aim.action = .select(control: number, option: found)
            aim.context.destination = .init("menu item", found, isWeb: false)
            return aim
        case .scroll(let number, let direction, _): return try await aimToScroll(action, number, isAcross: direction.isAcross, request)
        case .glide(let number, let glide): return try await aimToScroll(action, number, isAcross: glide.direction.isAcross, request)
        case .hover(let number):
            let (app, element, _) = try control(number)
            guard let frame = element.frame else { throw Problem("It isn't there any more.") }
            return Aim(action: action, app: app, context: plain(app, request), element: element, point: CGPoint(x: frame.midX, y: frame.midY))
        case .open(let name):
            guard let opening = Opening(name, apps: Array(await Desktop.installed().keys), home: .homeDirectory) else { throw Problem("I can't find “\(name)”.") }
            let app = await Desktop.front ?? App(pid: 0, name: "", bundle: "", isBrowser: false, engine: nil)
            var aim = Aim(action: action, app: app, context: plain(app, request))
            (aim.context.opening, aim.context.isOwn) = (opening, false)
            return aim
        case .menu(let path):
            let app = try await frontApp()
            try allow(action, request, in: app)
            let (item, titles) = try menuItem(path, in: app)
            var aim = try await focused(.menu(titles), request, in: app)
            aim.element = item
            return aim
        case .window(let name, let place):
            guard let app = await Desktop.running(named: name) else {
                guard place == .front else {
                    throw Problem(place == .minimize ? "\(name) isn't open, so there's nothing to minimize." : "\(name) isn't open. Open it first, then I can arrange it.")
                }
                return try await aim(.open(name), request)
            }
            return Aim(action: action, app: app, context: plain(app, request))
        case .wait:
            let app = try await frontApp()
            return Aim(action: action, app: app, context: plain(app, request))
        case .write(let name, let text, let send): return try await aimToWrite(name, text, send: send, request)
        case .click(let x, let y, let kind):
            let place: CGPoint
            if let point { place = point } else { place = try self.place(x, y) }
            let (app, element) = try await under(place)
            return try aimed(action, at: element, in: app, request, isDouble: kind == .double, point: place)
        case .drag(let x, let y, let toX, let toY):
            let start = try place(x, y), end = try place(toX, toY)
            let (app, element) = try await under(start), (other, goal) = try await under(end)
            var aim = try aimed(action, at: element, in: app, request, point: start)
            let drop = try aimed(action, at: goal, in: other, request)
            aim.context.destination = drop.context.target
            aim.context.isOwn = aim.context.isOwn || drop.context.isOwn
            aim.context.terminalProgram = terminalProgram(other, drop.context.target, drop.window)
            aim.end = end
            return aim
        case .point(let number, _):
            let (app, element, _) = try control(number)
            return Aim(action: action, app: app, context: plain(app, request), element: element)
        case .settings, .cover, .lock, .circle, .arrow, .clear, .run:
            let app = await Desktop.front ?? App(pid: 0, name: "", bundle: "", isBrowser: false, engine: nil)
            return Aim(action: action, app: app, context: plain(app, request))
        case .find:
            let app = try await frontApp()
            return Aim(action: action, app: app, context: plain(app, request))
        case .look, .say, .ask, .done, .ignore, .resume, .history, .until, .face, .learn, .goal, .unlock: throw Problem("That isn't done with hands.")
        }
    }

    private func aimToScroll(_ action: Action, _ number: Int?, isAcross: Bool, _ request: Request) async throws -> Aim {
        var app = try await frontApp(), places: [Scroller] = []
        if case .glide = action, !isNeverSeen(app), Self.wake(app) { try await Task.sleep(for: .milliseconds(400)) }
        if let number {
            let found = try control(number)
            app = found.app
            if let frame = found.element.frame { places = [Scroller(at: CGPoint(x: frame.midX, y: frame.midY), in: app, isAcross: isAcross, mayRead: !isNeverSeen(app))] }
        } else { places = await scrollers(in: app, isAcross: isAcross) }
        guard let first = places.first else { throw Problem("\(app.name) has nothing to scroll.") }
        return Aim(action: action, app: app, context: plain(app, request), point: first.point, scrollers: places)
    }

    private func plain(_ app: App, _ request: Request) -> ActionContext {
        var context = ActionContext(request.origin, said: request.said, app: app.name)
        (context.isOwn, context.place) = (app.isSamantha, request.words.place)
        return context
    }

    private func find(_ words: String) throws -> String {
        guard var shown else { throw Problem("Look at the screen first.") }
        let tree = shown.reading.tree
        let searches = Snapshot.searches(in: words).map { search in
            let matches = tree.controls(matching: search), listed = Array(matches.prefix(Snapshot.mostFound)), near = tree.textsApart(listed)
            let controls = listed.map { index in
                if !shown.order.contains(index) {
                    shown.order.append(index)
                    found.append(shown.reading.elements[index])
                }
                let number = shown.order.firstIndex(of: index)! + 1
                given[number] = shown.reading.elements[index]
                return tree.control(index, number: number, map: picture, near: near[index] ?? "")
            }
            return (search, controls, matches.count)
        }
        self.shown = shown
        let focused = tree.focused.flatMap(shown.order.firstIndex(of:)).map { $0 + 1 }
        return searches.map { Snapshot.found($0.1, of: $0.2, focused: focused, for: $0.0) }.joined(separator: "\n")
    }

    static func mayType(into context: ActionContext, number: Int) throws {
        guard context.target?.isText != true, context.terminalProgram == nil else { return }
        throw Problem("\(Snapshot.named(number, context.target?.label ?? "")) isn't a box to type in, so I typed nothing. Press it first if it opens one.")
    }

    static func empties(_ box: AXElement, _ node: ScreenTree.Node, within limit: Duration) async -> Bool {
        let end = ContinuousClock.now + limit
        repeat {
            if let text = box.text, isEmpty(text, node) { return true }
            guard (try? await Task.sleep(for: .milliseconds(50))) != nil else { return false }
        } while .now < end
        return false
    }

    private static func isSame(_ old: [AXElement], _ new: [AXElement], besides focused: [AXElement]) -> Bool {
        let (was, now) = (Set(old), Set(new))
        let (gone, came) = (old.filter { !now.contains($0) }, new.filter { !was.contains($0) })
        let moved = Set(focused + [old.last, new.last].compactMap { $0 })
        return gone.count <= 1 && came.count <= 1 && (gone + came).allSatisfy(moved.contains) && old.filter(now.contains) == new.filter(was.contains)
    }

    static func renumber(_ number: Int, _ given: inout [Int: AXElement], _ found: inout [AXElement], in shown: inout Shown) -> Int? {
        guard let element = given[number], let index = shown.reading.index(of: element) else { return nil }
        if !shown.order.contains(index) { (shown.order, found) = (shown.order + [index], found + [element]) }
        let now = shown.order.firstIndex(of: index)! + 1
        (given[number], given[now]) = (nil, element)
        return now
    }

    static func isGiven(_ number: Int, _ given: [Int: AXElement], in shown: Shown) -> Bool {
        shown.order.indices.contains(number - 1) && given[number] == shown.reading.elements[shown.order[number - 1]]
    }

    static func isOff(_ element: AXElement?) -> Bool { element?.bool(kAXEnabledAttribute) == false }

    static func greyedOut(_ action: Action, _ given: [Int: AXElement], in shown: Shown?) -> Problem? {
        guard action.acts, let number = action.control, let shown, isGiven(number, given, in: shown), isOff(given[number]) else { return nil }
        return .greyedOut(number, shown.reading.tree.label(shown.order[number - 1]))
    }

    static func filledBox(_ typed: Typed?, in request: UUID) -> (element: AXElement, node: ScreenTree.Node)? {
        typed.flatMap { $0.request == request ? filledBox($0.box) : nil }
    }

    private static func filledBox(_ element: AXElement) -> (element: AXElement, node: ScreenTree.Node)? {
        guard let text = element.text else { return nil }
        let node = Reading.node(element)
        return isEmpty(text, node) ? nil : (element, node)
    }

    static func keeping(_ found: [AXElement], from old: Shown?, in new: Shown) -> Shown? {
        guard let old, !found.isEmpty, old.app.pid == new.app.pid, old.reading.window == new.reading.window,
            isSame(old.order.dropLast(found.count).map({ old.reading.elements[$0] }), new.order.map({ new.reading.elements[$0] }), besides: [old, new].compactMap(\.focus))
        else { return nil }
        let places = found.compactMap(new.reading.index(of:))
        guard places.count == found.count else { return nil }
        var kept = new
        kept.order += places
        return kept
    }

    private func control(_ number: Int) throws -> (app: App, element: AXElement, around: Reading) {
        guard let shown, shown.order.indices.contains(number - 1) else { throw Problem("I don't see number \(number).") }
        let index = shown.order[number - 1], element = shown.reading.elements[index], tree = shown.reading.tree
        let now = Reading.around(element), place = now.index(of: element)!
        guard now.tree.nodes[place].role == tree.nodes[index].role, now.tree.label(place) == tree.label(index) else {
            throw Problem("“\(tree.label(index))” isn't there any more.")
        }
        return (shown.app, element, now)
    }

    private func under(_ point: CGPoint) async throws -> (App, AXElement) {
        guard let owner = await Desktop.owner(at: point), let app = await Desktop.app(owner) else { throw Problem("There is nothing there.") }
        guard !isNeverSeen(app) else { throw Self.neverLooked(app) }
        guard let element = try await app.element.exactElement(at: point) else { throw Problem("\(app.name) isn't saying what is at that spot, so I left it.") }
        return (app, named(at: point, under: element, in: app) ?? element)
    }

    private func named(at point: CGPoint, under element: AXElement, in app: App) -> AXElement? {
        guard let shown, shown.app.pid == app.pid, let hit = shown.reading.index(of: element) else { return nil }
        let tree = shown.reading.tree
        guard !tree.isControl(tree.pressed(hit)), let found = tree.control(at: point, inside: hit) else { return nil }
        return shown.reading.elements[found]
    }

    private func aimed(
        _ action: Action, at element: AXElement, in app: App, _ request: Request, isDouble: Bool = false, point: CGPoint? = nil,
        around: Reading? = nil
    ) throws -> Aim {
        let around = around ?? Reading.around(element), index = around.index(of: element)!, pressed = around.tree.pressed(index)
        var context = context(app, around, request)
        context.target = around.tree.pressedTarget(pressed, at: point)
        context.defaultButton = nil
        context.focus = app.element.element(kAXFocusedUIElementAttribute).flatMap { focus in
            let chain = Reading.chain(focus)
            return chain.index(of: focus).map(chain.tree.target)
        }
        if isDouble || around.tree.role(pressed) == "dock item", let file = around.tree.file(index) { context.opening = Opening(file: file) }
        let landing: String? = if case .click = action { around.tree.landing(pressed) } else { nil }
        return Aim(action: action, app: app, window: around.window, context: context, element: around.elements[pressed], point: point, landing: landing)
    }

    private func focused(_ action: Action, _ request: Request, in owner: App? = nil) async throws -> Aim {
        let app: App
        if let owner { app = owner } else { app = try await keyboardApp() }
        try allow(action, request, in: app)
        let focus = keyboard(app.element.element(kAXFocusedUIElementAttribute), for: action)
        var needsSurroundings = false, isAboutSelection = false
        switch action {
        case .key(let combo):
            needsSurroundings = ["return", "enter", "space"].contains(combo.key)
            isAboutSelection = ["delete", "forwarddelete", "x"].contains(combo.key) || app.name == "Finder" && ["o", "down"].contains(combo.key)
        case .menu: isAboutSelection = true
        default: break
        }
        var context: ActionContext, window = window(of: app)
        if let focus {
            let reading = needsSurroundings ? Reading.around(focus) : Reading.chain(focus)
            context = self.context(app, reading, request)
            window = reading.window ?? window
        } else {
            context = self.context(app, Reading(), request)
            if needsSurroundings, let button = window?.element(kAXDefaultButtonAttribute) {
                let around = Reading.around(button)
                context.defaultButton = around.index(of: button).map(around.tree.target)
            }
        }
        context.terminalProgram = terminalProgram(app, context.focus, window)
        if case .key(let combo) = action, !context.edits(with: combo) { context.keyMenu = Self.keyMenu(combo, in: app) }
        var aim = Aim(action: action, app: app, window: window, context: context, element: focus)
        if isAboutSelection, let focus, context.focus?.isText != true { noteSelection(around: focus, in: &aim) }
        return aim
    }

    private func noteSelection(around focus: AXElement, in aim: inout Aim) {
        aim.selection = selected(focus)
        let isFinder = aim.app.name == "Finder"
        let trees = aim.selection.prefix(isFinder ? 10 : 1).map { Reading.window($0, focus: nil).tree }
        aim.context.selection = trees.first.map { .init($0.label(0), count: aim.selection.count) }
        guard isFinder else { return }
        let files = trees.map { $0.file(0).map(Opening.init(file:)) }
        let program = files.first { if case .program? = $0 { true } else { false } }
        let isComplete = files.count == aim.selection.count && !files.contains(nil)
        aim.context.opening = program ?? (isComplete ? files.first ?? nil : nil)
    }

    private func noteSelection(pressing aim: inout Aim) {
        guard aim.selection.isEmpty, aim.context.focus?.isText != true, let focus = aim.app.element.element(kAXFocusedUIElementAttribute) else { return }
        switch aim.action {
        case .press, .click: noteSelection(around: focus, in: &aim)
        default: break
        }
    }

    func context(_ app: App, _ reading: Reading, _ request: Request) -> ActionContext {
        let window = reading.window ?? window(of: app), title = window?.label ?? ""
        let page = app.isBrowser && !reading.tree.hasPage ? window?.tab.page : nil
        var context = ActionContext(request.origin, said: request.said, app: app.name, isBrowser: app.isBrowser, window: title, page: page, tree: reading.tree)
        (context.isOwn, context.place) = (app.isSamantha, request.words.place)
        if !app.isBrowser {
            let isEdited = window?.element(kAXCloseButtonAttribute)?.bool(kAXEditedAttribute) ?? window?.bool(kAXEditedAttribute)
            context.hasUnsavedWork = title.hasPrefix("●") ? true : isEdited
        }
        return context
    }

    func terminalProgram(_ app: App, _ focus: ActionContext.Target?, _ window: AXElement?) -> String? {
        if Terminals.apps.contains(app.bundle) { return Terminals.program(under: app.pid, title: (window ?? self.window(of: app))?.label ?? "") }
        guard let focus else { return Terminals.isEditor(app.bundle) ? "" : nil }
        return Words.normalized(focus.label).first == "terminal" ? Terminals.program(under: app.pid, title: focus.label) : nil
    }

    private func selected(_ focus: AXElement) -> [AXElement] {
        var list: AXElement? = focus
        for _ in 0..<5 {
            guard let place = list else { return [] }
            var seen: Set<AXElement> = []
            let selected = (place.elements(kAXSelectedRowsAttribute) + place.elements(kAXSelectedChildrenAttribute)).filter { seen.insert($0).inserted }
            if !selected.isEmpty { return selected }
            list = place.parent
        }
        return []
    }

    static func pick(_ name: String, from items: [AXElement], or problem: ([String]) -> Problem) throws -> (item: AXElement, title: String) {
        let named = items.map(\.item)
        guard let place = Words.place(of: name, among: named.map(\.title)) else { throw problem(named.filter(\.isEnabled).map(\.title)) }
        return (items[place], named[place].title)
    }

    func menuItem(_ path: [String], in app: App) throws -> (AXElement, [String]) {
        var items = app.element.element(kAXMenuBarAttribute)?.children ?? [], titles: [String] = [], found: AXElement?
        for name in path {
            let match = try Self.pick(name, from: items) { .notInMenu(name, below: titles.last, of: app.name, holding: $0) }
            titles.append(match.title)
            found = match.item
            items = match.item.children.first { $0.role == kAXMenuRole }?.children ?? []
        }
        guard let found else { throw Problem("That isn't a menu.") }
        if found.bool(kAXEnabledAttribute) == false { throw Problem("“\(titles.last!)” can't be used right now.") }
        return (found, titles)
    }

    private func openMenu(of control: AXElement) async throws -> [AXElement] {
        if let open = Self.menu(of: control) { return open }
        if control.perform(kAXPressAction) != .success { control.perform(kAXShowMenuAction) }
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(25))
            if let open = Self.menu(of: control) { return open }
        }
        throw Problem("Its list didn't open.")
    }

    private static func menu(of control: AXElement) -> [AXElement]? {
        control.children.first { $0.role == kAXMenuRole }.map(\.children).flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func openList(of control: AXElement) async -> [String]? {
        guard control.role == kAXPopUpButtonRole else { return nil }
        for _ in 0..<8 {
            if let open = menu(of: control) { return open.map(\.label).filter { !$0.isEmpty } }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return nil
    }

    private func choice(_ option: String, in control: AXElement) async throws -> String {
        let items = try await openMenu(of: control)
        defer { control.children.first { $0.role == kAXMenuRole }?.perform(kAXCancelAction) }
        return try Self.pick(option, from: items) { .notInList(option, holding: $0) }.title
    }

    private func told(carryingOut aim: Aim, _ request: Request) async throws -> ActionOutcome? {
        try await getReady(for: aim, request)
        defer { early = nil }
        try Task.checkCancellation()
        do { if let text = try await carryOut(aim, request) { return .text(text) } } catch is CancellationError { return .stopped(isBegun: true) }
        return aim.landing.map(ActionOutcome.landed)
    }

    private func getReady(for aim: Aim, _ request: Request) async throws {
        try Task.checkCancellation()
        let target = aim.element ?? typed?.box
        if Self.typesAgain(aim.action, into: target, after: went, in: request.words.id) {
            throw DoneBefore(text: "Its text already went, when the box emptied")
        }
        if Self.showsLate(aim.action, into: target, after: unseen, in: request.words.id, reads: \.text) {
            unseen = nil
            throw DoneBefore(text: "Its text is in the box, it only showed late")
        }
        await tellWhere(aim, request, asks: false)
        switch aim.action {
        case .press, .click, .select, .slide, .drag, .type(control: _?, _): try await show(aim)
        default: break
        }
        await expect(aim, request)
    }

    private func carryOut(_ aim: Aim, _ request: Request) async throws -> String? {
        let sends = gate.sends(aim.action, aim.context), wasOff = Self.isOff(aim.element), greyedOut = Self.greyedOut(aim.action, given, in: shown)
        let box = sends ? messageBox(aim) : Self.takesBox(aim) ? Self.filledBox(typed, in: request.words.id) : nil
        var told: String?
        switch aim.action {
        case .click(_, _, let kind): if let element = aim.element { try await click(element, kind, aim) }
        case .drag: if let start = aim.point, let end = aim.end { await fingers.drag(from: start, to: end) }
        case .press(let number, let kind):
            if let element = aim.element {
                try await press(element, kind, aim, byNumber: number != nil)
                if let number, let options = await Self.openList(of: element) { told = Snapshot.openedList(options, number: number) }
            }
        case .type(let number, let text):
            if number != nil, let element = aim.element { try await focus(element, aim) } else { try isStillThere(aim) }
            try await insert(text, aim, in: request.words.id, replacing: number != nil && aim.context.target.map { $0.isText && $0.role != "text area" } == true)
        case .read:
            guard let element = aim.element else { break }
            return Reading.window(element, focus: nil).tree.text(of: 0)
        case .key(let combo):
            try isStillThere(aim)
            try await key(combo)
        case .copy:
            try isStillThere(aim)
            let before = await Clipboard.count
            try await key(KeyCombo([.cmd], "c"))
            try await wait(for: "Nothing is selected to copy.") { await Clipboard.count != before }
        case .paste:
            try isStillThere(aim)
            try await key(KeyCombo([.cmd], "v"))
        case .select(_, let option):
            guard let element = aim.element else { break }
            guard let item = try await openMenu(of: element).first(where: { $0.label == option }) else { throw Problem("“\(option)” isn't there any more.") }
            try Self.pressed(item)
        case .slide(_, let percent):
            guard let element = aim.element else { break }
            return try await slide(element, to: percent / 100, aim)
        case .scroll(_, let direction, let pixels):
            guard let point = aim.point else { break }
            if await Desktop.pointer != point { await fingers.move(to: point) }
            await fingers.scroll(at: point, direction, pixels: pixels)
        case .glide(_, let glide): do { try await self.glide(glide, over: aim.scrollers, in: aim.app) } catch is CancellationError {}
        case .hover: if let point = aim.point { await fingers.move(to: point) }
        case .open:
            if let opening = aim.context.opening { try await open(opening, aim) }
        case .menu: if let item = aim.element { try Self.pressed(item) }
        case .window(_, let place): try await arrange(aim.app, place)
        case .settings(let pane):
            await showSettings(pane)
            guard await FrontApp.becomesSamantha() else { throw Problem("My Settings window didn't come to the front.") }
        case .write(_, let text, _):
            told = try await write(aim, in: request.words.id)
            if told != nil, let box = aim.element { went = Typing(request: request.words.id, box: box, text: text) }
        case .wait(let milliseconds): try await Task.sleep(for: .milliseconds(min(milliseconds, 10_000)))
        case .point:
            guard let frame = aim.element?.frame else { throw Problem("It isn't there any more.") }
            await teach(.target(frame), request)
        case .circle(let x, let y, let radius):
            let middle = try place(x, y)
            await teach(.circle(middle, radius: max(12, (picture?.pointsPerPixel ?? 1) * CGFloat(radius))), request)
        case .arrow(let x, let y, let toX, let toY): await teach(.arrow(try place(x, y), try place(toX, toY)), request)
        case .clear: await endLesson()
        case .cover: try await cover()
        case .lock: try await lock()
        case .run(let command): return try await Shell.run(command)
        case .find(let words): return try find(words)
        case .look, .say, .ask, .done, .ignore, .resume, .history, .until, .face, .learn, .goal, .unlock: break
        }
        if SafetyGate.copies(aim.action, aim.context) { copied = request.words.id }
        if sends, !wasOff {
            let earlier = sent?.request == request.words.id ? sent?.conversations ?? [] : []
            sent = (request.words.id, earlier.union([aim.context.conversation]))
        }
        guard let box, await Self.empties(box.element, box.node, within: .milliseconds(sends ? 1_500 : 600)) else {
            if told == nil, aim.action.typedText == nil, let greyedOut { throw greyedOut }
            return told
        }
        went = Typing(request: request.words.id, box: box.element, text: box.node.value ?? "")
        return sends ? ActionOutcome.messageWent : "The box you typed in is empty now, so its text went with the press."
    }

    struct Typed {
        let box: AXElement, request: UUID
    }

    struct Typing {
        let request: UUID, box: AXElement, text: String
        var before = ""
    }

    struct DoneBefore: Error {
        let text: String
    }

    static func typesAgain(_ action: Action, into target: AXElement?, after earlier: Typing?, in request: UUID) -> Bool {
        guard let text = action.typedText, let earlier, let target, earlier.request == request, earlier.box == target else { return false }
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && Words.normalized(text) == Words.normalized(earlier.text)
    }

    static func showsLate(_ action: Action, into target: AXElement?, after unseen: Typing?, in request: UUID, reads: (AXElement) -> String?) -> Bool {
        guard let unseen, typesAgain(action, into: target, after: unseen, in: request) else { return false }
        return holds(reads(unseen.box), unseen.text, since: unseen.before)
    }

    private static func takesBox(_ aim: Aim) -> Bool {
        switch aim.action {
        case .press, .click: aim.context.target?.role == "button"
        default: false
        }
    }

    private func messageBox(_ aim: Aim) -> (element: AXElement, node: ScreenTree.Node)? {
        if case .write = aim.action { return nil }
        guard let shown, shown.app.pid == aim.app.pid, let index = shown.reading.tree.messageField() else { return nil }
        return Self.filledBox(shown.reading.elements[index])
    }

    private func isStillThere(_ aim: Aim) throws {
        let focus = aim.app.element.element(kAXFocusedUIElementAttribute)
        guard focus == aim.element || keyboard(focus, for: aim.action) == aim.element else { throw Problem("The screen just changed, so I stopped.") }
    }

    private func keyboard(_ focus: AXElement?, for action: Action) -> AXElement? {
        guard let focus, Self.editsText(action), let field = typed?.box, focus.bool(kAXSelectedAttribute) == true,
            let list = sequence(first: focus, next: \.parent).prefix(5).first(where: { $0.role == kAXListRole }),
            field.elements(kAXLinkedUIElementsAttribute).contains(list)
        else { return focus }
        return field
    }

    static func editsText(_ action: Action) -> Bool {
        switch action {
        case .type(nil, _), .paste: true
        case .key(let combo): ["delete", "forwarddelete", "space"].contains(combo.key) || combo.key.count == 1
        default: false
        }
    }

    func key(_ combo: KeyCombo) async throws {
        guard let (code, flags) = await Keyboard.current()?.key(combo) else { throw Problem("Your keyboard has no “\(combo.key)” key.") }
        await fingers.press(code, flags)
    }

    func wait(for problem: String, _ milliseconds: Int = 500, _ isDone: () async -> Bool) async throws {
        for _ in 0..<(milliseconds / 25) {
            if await isDone() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw Problem(problem)
    }

    private func press(_ element: AXElement, _ kind: Action.Click, _ aim: Aim, byNumber: Bool) async throws {
        if byNumber, kind == .left {
            if aim.context.target?.isText == true { return try await focus(element, aim) }
            if element.can(kAXPressAction) {
                if Self.takesPress(element) { return }
            } else if element.canSet(kAXSelectedAttribute), element.set(kAXSelectedAttribute, kCFBooleanTrue) == .success {
                var list = element.parent
                for _ in 0..<3 {
                    guard let place = list else { break }
                    if place.canSet(kAXFocusedAttribute), place.set(kAXFocusedAttribute, kCFBooleanTrue) == .success { break }
                    list = place.parent
                }
                return
            }
        }
        try await click(element, kind, aim)
    }

    private static func takesPress(_ element: AXElement) -> Bool { [.success, .cannotComplete].contains(element.perform(kAXPressAction)) }

    static func pressed(_ item: AXElement) throws {
        guard takesPress(item) else { throw Problem("“\(item.label)” didn't take the press.") }
    }

    private func click(_ element: AXElement, _ kind: Action.Click, _ aim: Aim) async throws {
        await fingers.click(try await reachable(element, aim) { Self.places(on: element) }, kind)
    }

    private static func places(on element: AXElement) -> [CGPoint] {
        element.frame.map { frame in [0.5, 0.25, 0.75, 0.1].map { CGPoint(x: frame.minX + frame.width * $0, y: frame.midY) } } ?? []
    }

    private func visible(_ element: AXElement, _ aim: Aim, among spots: [CGPoint]) async throws -> CGPoint? {
        for point in spots where await Desktop.owner(at: point) == aim.app.pid {
            if try await lands(on: element, at: point, aim) { return point }
        }
        return nil
    }

    private func reachable(_ element: AXElement, _ aim: Aim, among spots: () -> [CGPoint]) async throws -> CGPoint {
        if let point = aim.point, await Desktop.owner(at: point) == aim.app.pid {
            guard try await lands(on: element, at: point, aim) else { throw Problem.moved }
            return point
        }
        for attempt in 0..<3 where aim.point == nil {
            if let point = try await visible(element, aim, among: spots()) { return point }
            if attempt == 0 { _ = await Desktop.bringForward(aim.app); window(of: aim.app)?.perform(kAXRaiseAction) } else { element.perform("AXScrollToVisible") }
            try await Task.sleep(for: .milliseconds(150))
        }
        throw Problem("\(aim.name(or: "That")) is covered or out of view.")
    }

    private func slide(_ element: AXElement, to wanted: Double, _ aim: Aim) async throws -> String {
        let ways = slidingWays ?? SlideWay.chosen(onPage: Reading.chain(element).tree.hasPage)
        let landing = try await Slider.slide(
            to: wanted, by: ways, read: { Slider(element) }, move: { try await move(element, by: $0, to: $1, aim) }, pause: { try await Task.sleep(for: $0) })
        switch landing {
        case .moved(let slider): return slider.landed
        case .stayed(let slider?): throw Problem("\(aim.name(or: "That slider")) stayed at \(slider.at ?? "the same place").")
        case .stayed(nil): throw Problem("\(aim.name(or: "That slider")) isn't there any more.")
        }
    }

    private func move(_ element: AXElement, by way: SlideWay, to share: Double, _ aim: Aim) async throws -> Bool {
        func goal() -> [CGPoint] { Slider(element).map { [$0.point(at: share)] } ?? [] }
        switch way {
        case .value: return Slider.set(element, to: share)
        case .click:
            try await approach(element, aim)
            let point = try await reachable(element, aim, among: goal)
            try Task.checkCancellation()
            await fingers.click(point, .left)
        case .drag:
            try await approach(element, aim)
            guard Slider(element)?.knobPoint != nil else { return false }
            let end = try await reachable(element, aim, among: goal)
            let start = try await reachable(element, aim) { Slider(element)?.knobPoint.map { [$0] } ?? [] }
            try Task.checkCancellation()
            await fingers.drag(from: start, to: end)
        }
        return true
    }

    private func approach(_ element: AXElement, _ aim: Aim) async throws {
        _ = await Desktop.bringForward(aim.app)
        guard let frame = element.frame else { return }
        for point in Slider.approaches(to: frame) {
            await fingers.move(to: point)
            try await Task.sleep(for: .milliseconds(300))
            if let now = element.frame, min(now.width, now.height) >= 4 { return }
        }
    }

    private func lands(on element: AXElement, at point: CGPoint, _ aim: Aim) async throws -> Bool {
        func isIt(_ there: AXElement?) -> Bool {
            guard let there else { return false }
            return isPart(there, of: element) || aim.point != nil && named(at: point, under: there, in: aim.app) == element
        }
        if isIt(aim.app.element.element(at: point)) { return true }
        return isIt(try await aim.app.element.exactElement(at: point))
    }

    private func isPart(_ there: AXElement, of element: AXElement) -> Bool {
        if there == element { return true }
        let chain = Reading.chain(there)
        guard let index = chain.index(of: there) else { return false }
        let pressed = chain.tree.pressed(index)
        return chain.elements[pressed] == element || !chain.tree.isControl(pressed) && chain.index(of: element) != nil
    }

    func focus(_ element: AXElement, _ aim: Aim) async throws {
        _ = await Desktop.bringForward(aim.app)
        if hasFocus(element, in: aim.app) { return }
        element.set(kAXFocusedAttribute, kCFBooleanTrue)
        do { try await wait(for: "", 200) { hasFocus(element, in: aim.app) } } catch is Problem {
            var plain = aim
            plain.point = nil
            try await click(element, .left, plain)
            try await wait(for: "That field can't be typed in.") { hasFocus(element, in: aim.app) }
        }
    }

    func hasFocus(_ element: AXElement, in app: App) -> Bool {
        guard let focus = app.element.element(kAXFocusedUIElementAttribute) else { return false }
        return focus == element || Reading.chain(focus).index(of: element) != nil
    }

    private func insert(_ text: String, _ aim: Aim, in request: UUID, replacing: Bool) async throws {
        let field = keyboard(aim.app.element.element(kAXFocusedUIElementAttribute), for: aim.action)
        if let field, Self.fieldRoles.contains(field.role) { typed = Typed(box: field, request: request) }
        let isReadable = aim.context.terminalProgram == nil && field?.text != nil
        var before = isReadable ? field?.text ?? "" : ""
        if replacing, !before.isEmpty {
            guard before != text else { return }
            try await key(KeyCombo([.cmd], "a"))
            if text.isEmpty { return try await key(KeyCombo([], "delete")) }
            before = ""
        }
        unseen = isReadable ? field.map { Typing(request: request, box: $0, text: text, before: before) } : nil
        func hasArrived() -> Bool { !isReadable || field.map { Self.arrived(text, in: $0, since: before) } == true }
        if text.count <= 400, !aim.isInAddressBar, !text.contains(where: { $0.isNewline || $0 == "\t" }) {
            await fingers.type(text)
            try Task.checkCancellation()
            try await wait(for: Self.notSeen, Self.arrival) { hasArrived() }
        } else {
            try await paste(text, within: Self.arrival, or: Self.notSeen) { hasArrived() }
        }
        unseen = nil
    }

    func paste(_ text: String, within milliseconds: Int, or problem: String, until arrived: () async -> Bool) async throws {
        let lent = await Clipboard.put(text)
        do {
            try await key(KeyCombo([.cmd], "v"))
            try await Task.sleep(for: .milliseconds(250))
            try await wait(for: problem, milliseconds, arrived)
        } catch {
            await Clipboard.putBack(lent)
            throw error
        }
        await Clipboard.putBack(lent)
    }

    static func holds(_ now: String?, _ text: String, since before: String) -> Bool {
        func plain(_ text: String) -> String { String(text.lowercased().filter { $0.isLetter || $0.isNumber }) }
        guard let now else { return false }
        let wanted = plain(text)
        return wanted.isEmpty ? now != before : plain(now).contains(wanted) && now != before
    }

    private func arrange(_ app: App, _ place: Action.Placement) async throws {
        guard let window = window(of: app) else {
            guard place == .front else { throw Problem("\(app.name) has no open window.") }
            return try await Desktop.open(.app(app.name))
        }
        if place == .minimize {
            guard window.set(kAXMinimizedAttribute, kCFBooleanTrue) == .success else { throw Problem("This window can't be minimized.") }
            return
        }
        if window.bool(kAXMinimizedAttribute) == true { window.set(kAXMinimizedAttribute, kCFBooleanFalse) }
        guard await Desktop.bringForward(app) else { throw Problem("\(app.name) didn't come to the front.") }
        switch place {
        case .front: return
        case .fullScreen, .windowed: return try await turn(window, of: app, toFullScreen: place == .fullScreen)
        default: break
        }
        guard let area = await Desktop.display(showing: window.frame ?? .zero)?.usable else { return }
        let frame = switch place {
        case .left: CGRect(x: area.minX, y: area.minY, width: (area.width / 2).rounded(), height: area.height)
        case .right: CGRect(x: area.midX.rounded(), y: area.minY, width: (area.width / 2).rounded(), height: area.height)
        default: area
        }
        window.resize(to: frame.size)
        guard window.move(to: frame.origin) == .success else { throw Problem("This window can't be moved.") }
        window.resize(to: frame.size)
    }

    private func turn(_ window: AXElement, of app: App, toFullScreen isFull: Bool) async throws {
        guard !isFull || !app.isBrowser else { throw Problem("A browser would show its whole page, not the video. For a video, press its player's own full screen button. For the page, press ctrl+cmd+f.") }
        guard window.fillsScreen != isFull else { throw Problem("\(app.name) \(isFull ? "is already" : "isn't") in full screen.") }
        window.fillScreen(isFull)
        for _ in 0..<30 where window.fillsScreen != isFull { try await Task.sleep(for: .milliseconds(100)) }
        guard window.fillsScreen == isFull else { throw Problem("\(app.name) didn't \(isFull ? "go into" : "leave") full screen.") }
    }
}

private extension Action {
    var typedText: String? {
        switch self {
        case .type(_, let text), .write(_, let text, _): text
        default: nil
        }
    }
}
