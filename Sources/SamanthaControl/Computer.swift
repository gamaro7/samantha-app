import ApplicationServices
import Foundation
import SamanthaCore

/// Her hands and eyes. Whatever is done on the Mac goes through `run`, which asks the gate about each action.
public actor Computer: Hands {
    /// What the user asked for, and how far it is.
    struct Request: Sendable {
        let origin: ActionContext.Origin
        let words: UserRequest
        var said: String { words.said }
    }
    /// Requests whose one message has been sent. Permission to send covers no more than that.
    private var sent: Set<UUID> = []

    /// The controls that have a number now.
    struct Shown: Sendable {
        let app: App
        let reading: Reading
        let order: [Int]
    }

    /// One action, with everything it touches on the screen as it is now.
    struct Aim: Sendable {
        var action: Action
        var app: App
        /// The one it happens in, which isn't always the one in front.
        var window: AXElement?
        var context: ActionContext
        var element: AXElement?
        var point: CGPoint?
        var end: CGPoint?
        /// What "delete" would delete.
        var selection: [AXElement] = []

        /// Nothing that mattered to the answer has changed. Text further away may, such as a clock.
        func isSame(as other: Aim) -> Bool {
            func close(_ context: ActionContext) -> ActionContext {
                var context = context
                for part in [\ActionContext.target, \.focus, \.destination, \.defaultButton] { context[keyPath: part]?.further = "" }
                return context
            }
            return app.pid == other.app.pid && window == other.window && action == other.action && element == other.element && selection == other.selection
                && close(context) == close(other.context)
        }
    }

    /// Something drawn over the screen. Clicks go through it.
    public enum Mark: Equatable, Sendable {
        case number(Int, CGRect)
        /// Where she is about to act.
        case target(CGRect)
        /// For teaching: a control with a few words, a circle and an arrow.
        case label(String, CGRect)
        case circle(CGPoint, radius: CGFloat)
        case arrow(CGPoint, CGPoint)
    }

    var gate = SafetyGate()
    let fingers = Fingers()
    private var shown: Shown?
    /// Where the last picture came from. Positions the AI gives are pixels in it.
    private var picture: ScreenMap?
    private var last: InstantCommand?
    /// Being read while the user speaks.
    private var early: (app: App, at: ContinuousClock.Instant, reading: Task<Shown?, Never>)?
    private var isShownEarly = false
    /// The AI that was written to last.
    var watch: AnswerWatch?
    let isAssistant: @Sendable (String) -> Bool
    /// Draws all marks there should be now.
    private let draw: @Sendable ([Mark]) async -> Void
    private var numbers: [Mark] = [], lesson: [Mark] = [], target: Mark?
    private var hasNumbers = false
    /// What the lesson belongs to. It goes away with the next request, or after a while.
    private var lessonID: UUID?
    private var lessonTimer: Task<Void, Never>?, targetTimer: Task<Void, Never>?

    public init(isAssistant: @escaping @Sendable (String) -> Bool = Assistant.isApp, draw: @escaping @Sendable ([Mark]) async -> Void = { _ in }) {
        (self.isAssistant, self.draw) = (isAssistant, draw)
    }

    /// What the user set in Settings.
    public func use(_ rules: ControlRules) { gate.rules = rules }

    public static var isAllowed: Bool { AXIsProcessTrusted() }

    /// Adds the app to the list in System Settings, and opens macOS's own question the first time.
    public static func askForPermission() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }

    /// The app and window in front, which is all that goes with plain conversation.
    public func place() async -> String {
        guard let app = await Desktop.front, !app.isSamantha else { return Snapshot(app: "", window: "").place }
        return Snapshot(app: app.name, window: Self.isAllowed && !isNeverSeen(app) ? window(of: app)?.label ?? "" : "").place
    }

    // MARK: - Instant commands

    public func perform(_ command: InstantCommand, for request: UserRequest) async -> ActionOutcome {
        guard Self.isAllowed else { return .problem("I need Accessibility in System Settings before I can press or type.") }
        await endLesson()
        guard var command = command.resolved(after: last) else { return .problem("There is nothing to repeat yet.") }
        // Nobody means a number they can't see. But "5" can be a key of a calculator.
        if case .click(.number(let number), let kind) = command, !hasNumbers { command = .click(.label("\(number)"), kind) }
        do {
            // Numbers stay what they are while the user can see them.
            if command.needsControls, !command.isByNumber {
                // What was read while the user spoke will do, if what they mean is in it and still there.
                try await look(within: .seconds(10))
                if isShownEarly, !canDo(command) { try await look() }
            }
            let screen = try await screen(for: command)
            switch command.plan(on: screen) {
            case .problem(let problem): return .problem(problem)
            case .numbers(let isOn): return await showNumbers(isOn)
            case .act(let actions):
                // The same number is something else by then.
                last = command.isByNumber ? nil : command
                let outcome = await run(actions[...], Request(origin: .user, words: request))
                // Whatever was numbered has probably moved.
                if hasNumbers { await showNumbers(false) }
                return outcome
            }
        } catch let lost as AppLost { return .lost(lost.text) } catch { return .problem(Self.describe(error)) }
    }

    // MARK: - What an AI asks for

    public func perform(_ action: Action, for request: UserRequest) async -> ActionOutcome { await perform([action], for: request) }

    public func perform(_ actions: [Action], for request: UserRequest) async -> ActionOutcome {
        guard Self.isAllowed else { return .problem("I need Accessibility in System Settings before I can press or type.") }
        if lessonID != request.id { await endLesson() }
        return await run(actions[...], Request(origin: .ai, words: request))
    }

    private func screen(for command: InstantCommand) async throws -> Snapshot {
        guard command.needsControls, let shown else { return Snapshot(app: try await frontApp().name, window: "") }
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

    /// Shows where she is about to act. It stays for a moment, and holds nothing up unless the user wants to follow.
    private func show(_ aim: Aim) async throws {
        let frame = aim.point.map { CGRect(x: $0.x - 14, y: $0.y - 14, width: 28, height: 28) } ?? aim.element?.frame
        guard let frame, frame.width < 1_200 || frame.height < 400 else { return }
        targetTimer?.cancel()
        target = .target(frame)
        await drawAll()
        targetTimer = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            target = nil
            await drawAll()
        }
        if gate.rules.isSlow { try await Task.sleep(for: .milliseconds(400)) }
    }

    // MARK: - Looking

    /// Password managers and what the user added. Their text stays out of everything, not only out of pictures.
    private func isNeverSeen(_ app: App) -> Bool {
        ScreenCapture.passwordManagers.union(gate.rules.neverSeen).contains { ScreenCapture.belongs(app.bundle, to: $0) }
    }

    /// Reads the window in front and numbers its controls.
    @discardableResult
    public func look() async throws -> Snapshot {
        early = nil
        return try await look(within: .zero)
    }

    /// The same for an AI, which may be shown what was read at the end of the user's words.
    public func lookAhead() async throws -> Snapshot { try await look(within: .milliseconds(1_200)) }

    /// Called as the user begins to speak, and when they pause.
    public func prepare() async {
        guard Self.isAllowed, let app = await Desktop.front, !app.isSamantha, !isNeverSeen(app), !hasNumbers else { return }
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
        guard !isNeverSeen(app) else {
            shown = nil
            throw Problem("\(app.name) is an app I never look at.")
        }
        var shown: Shown?
        if let early, early.app == app, .now - early.at < age, let found = await early.reading.value,
            found.reading.window == window(of: app), found.reading.tree.nodes.first?.title == found.reading.window?.string(kAXTitleAttribute) ?? "" { shown = found }
        isShownEarly = shown != nil
        if shown == nil {
            do { shown = try await Self.read(app) } catch {
                if let lost = await lost(app) { throw AppLost(lost) }
                throw error
            }
        }
        self.shown = shown
        // The numbers on screen have to be the ones that count.
        if hasNumbers { await showNumbers(true) }
        return snapshot(of: shown!)
    }

    private static func read(_ app: App) async throws -> Shown {
        let element = app.element
        guard let window = element.element(kAXFocusedWindowAttribute) ?? element.element(kAXMainWindowAttribute) else {
            throw Problem("\(app.name) has no open window.")
        }
        let focus = element.element(kAXFocusedUIElementAttribute)
        var reading = Reading.window(window, focus: focus)
        if app.isChromium || app.isElectron, !reading.tree.hasPage {
            wake(app)
            for _ in 0..<12 where !reading.tree.hasPage {
                try await Task.sleep(for: .milliseconds(120))
                reading = Reading.window(window, focus: focus)
            }
        }
        let area = reading.tree.nodes.first?.frame ?? .infinite
        return Shown(app: app, reading: reading, order: reading.tree.snapshot(app: app.name, window: "", area: area).order)
    }

    /// A picture of the display that the window in front is on.
    public func photograph() async throws -> Photograph {
        let app = try await frontApp()
        let taken = try await ScreenCapture.take(showing: window(of: app)?.frame ?? .zero, hidden: gate.rules.neverSeen)
        picture = taken.map
        return Photograph(jpeg: taken.jpeg, width: taken.map.width, height: taken.map.height)
    }

    /// The same positions without a picture, for tests that have no Screen Recording permission.
    package func measure() async throws -> ScreenMap {
        guard let display = await Desktop.display(showing: window(of: try await frontApp())?.frame ?? .zero) else { throw Problem("I can't find a display.") }
        let map = ScreenMap(display: display.id, area: display.frame, scale: display.scale)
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
        return shown.reading.tree.snapshot(app: shown.app.name, window: window?.title ?? "", area: window?.frame ?? .infinite).snapshot
    }

    /// Chrome and Electron apps show their controls only after being asked, and then need a moment.
    static func wake(_ app: App) {
        if app.isElectron { app.element.set("AXManualAccessibility", kCFBooleanTrue) }
        if app.isChromium { app.element.set("AXEnhancedUserInterface", kCFBooleanTrue) }
    }

    private func frontApp() async throws -> App {
        guard let app = await Desktop.front else { throw Problem("No app is in front.") }
        guard !app.isSamantha else { throw Problem("I don't control my own windows.") }
        return app
    }

    /// The app that gets the keys. A launcher such as Spotlight gets them without being in front.
    private func keyboardApp() async throws -> App {
        // After the user typed to her, the keyboard takes a moment to go back.
        for _ in 0..<20 {
            if let pid = AXElement.system.element(kAXFocusedApplicationAttribute)?.pid {
                if pid != getpid(), let app = await Desktop.app(pid) { return app }
            } else if let app = await Desktop.front, !app.isSamantha { return app }
            try await Task.sleep(for: .milliseconds(25))
        }
        throw Problem("I don't control my own windows.")
    }

    // MARK: - Acting

    static func describe(_ error: any Error) -> String { (error as? Problem)?.text ?? "That didn't work." }

    /// Every action passes here, one after another, until one has to be asked about or fails.
    func run(_ actions: ArraySlice<Action>, _ request: Request) async -> ActionOutcome {
        var rest = actions
        while let action = rest.popFirst() {
            do {
                try Task.checkCancellation()
                var aim = try await aim(action, request)
                switch decide(&aim, request) {
                case .allow:
                    if let text = try await carryOut(aim, request) { return .text(text) }
                case .refuse(let why): return .problem("I can't do that: \(why).")
                case .ask(let risk):
                    let (asked, rest) = (aim, rest)
                    return .question(Question(about: aim.action, risk, aim.context)) { await self.goOn(asked, risk, rest, request) }
                }
            } catch is CancellationError { return .done } catch { return await failed(error, action) }
        }
        return .done
    }

    /// In an app that was closed or is frozen, everything fails in its own way. So first see whether it still answers.
    private func failed(_ error: any Error, _ action: Action) async -> ActionOutcome {
        let app: App? = switch action {
        case .write(let name, _, _), .window(let name, _): await Desktop.running(named: name)
        default: if action.control == nil { await Desktop.front } else { shown?.app }
        }
        if let app, let lost = await lost(app) { return .lost(lost) }
        return .problem(Self.describe(error))
    }

    /// Nil while it answers. One that is only busy gets three seconds.
    private func lost(_ app: App) async -> String? {
        let end = ContinuousClock.now + .seconds(3)
        repeat {
            guard await Desktop.app(app.pid) != nil else { return "\(app.name) was closed." }
            if app.element.answers { return nil }
            try? await Task.sleep(for: .milliseconds(200))
        } while .now < end && !Task.isCancelled
        return "\(app.name) isn’t responding."
    }

    /// After a yes. The answer was about what was on screen then, so it must still be there.
    private func goOn(_ asked: Aim, _ risk: Risk, _ rest: ArraySlice<Action>, _ request: Request) async -> ActionOutcome {
        do {
            var aim = try await aim(asked.action, request, at: asked.point)
            if asked.context.recipients != aim.context.recipients { aim.context.recipients = recipients(aim) }
            guard aim.isSame(as: asked), [.allow, .ask(risk)].contains(gate.decide(aim.action, aim.context)) else {
                return .problem("The screen changed while I was asking, so I left it.")
            }
            // This was the one message.
            if risk == .send { sent.insert(request.words.id) }
            if let text = try await carryOut(aim, request) { return .text(text) }
        } catch is CancellationError { return .done } catch { return await failed(error, asked.action) }
        return await run(rest, request)
    }

    /// What the gate says. Before something is sent without asking, it is made sure who gets it.
    private func decide(_ aim: inout Aim, _ request: Request) -> Decision {
        var context = aim.context
        context.hasSent = true
        let strict = gate.decide(aim.action, context)
        guard strict == .ask(.send), !sent.contains(request.words.id) else { return strict }
        aim.context.recipients = recipients(aim)
        let decision = gate.decide(aim.action, aim.context)
        if decision == .allow { sent.insert(request.words.id) }
        return decision
    }

    /// Reading the whole window takes time, so it is only done for something that sends.
    func recipients(_ aim: Aim) -> [String] {
        guard let window = aim.window ?? window(of: aim.app) else { return [] }
        return people(Reading.window(window, focus: nil), in: aim.app)
    }

    func people(_ reading: Reading, in app: App) -> [String] {
        let title = reading.window?.label ?? ""
        let found = ActionContext(.ai, said: "", app: app.name, isBrowser: app.isBrowser, window: title, page: nil, tree: reading.tree).recipients
        // The title of a chat names everyone. Otherwise someone could be in the part that wasn't read.
        return reading.isWhole || reading.tree.addressees.isEmpty && !found.isEmpty ? found : found + [ActionContext.unreadable]
    }

    func window(of app: App) -> AXElement? {
        let element = app.element
        return element.element(kAXFocusedWindowAttribute) ?? element.element(kAXMainWindowAttribute) ?? element.elements(kAXWindowsAttribute).first
    }

    /// The AI that was written to last, and what it answered.
    public func answer() async -> AssistantAnswer? {
        guard let watch else { return nil }
        // Reading takes a while, so it doesn't hold up anything else she does.
        let reading = Task.detached { await watch.answer() }
        let text = await withTaskCancellationHandler { await reading.value } onCancel: { reading.cancel() }
        guard self.watch?.id == watch.id else { return nil }
        self.watch = nil
        return text.map { AssistantAnswer(name: watch.name, text: $0) }
    }

    // MARK: - Aiming

    func aim(_ action: Action, _ request: Request, at point: CGPoint? = nil) async throws -> Aim {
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
            return aim
        case .read(let number):
            let (app, element, around) = try control(number)
            return try aimed(action, at: element, in: app, request, around: around)
        case .type(nil, _):
            var aim = try await focused(action, request)
            aim.context.target = aim.context.focus
            return aim
        case .key, .copy, .paste: return try await focused(action, request)
        case .select(let number, let option):
            let (app, element, around) = try control(number)
            var aim = try aimed(action, at: element, in: app, request, around: around)
            // Its list is opened to see what is in it, and that is a press like any other.
            guard let list = aim.context.target, ["pop-up button", "menu button"].contains(list.role),
                [.allow, .ask(.anything)].contains(gate.decide(.press(control: number), aim.context))
            else {
                throw Problem("#\(number) isn't a list I can choose from. Press it instead.")
            }
            let found = try await choice(option, in: element)
            aim.action = .select(control: number, option: found.label)
            aim.context.destination = .init("menu item", found.label, isWeb: false)
            return aim
        case .scroll(let number, _, _):
            var place: CGPoint?
            var app = try await frontApp()
            if let number {
                let found = try control(number)
                (app, place) = (found.app, found.element.frame.map { CGPoint(x: $0.midX, y: $0.midY) })
            } else if let frame = window(of: app)?.frame {
                // Where the pointer is, if it is over the window. Otherwise the middle.
                let pointer = await Desktop.pointer
                place = frame.contains(pointer) ? pointer : CGPoint(x: frame.midX, y: frame.midY)
            }
            guard let place else { throw Problem("\(app.name) has nothing to scroll.") }
            return Aim(action: action, app: app, context: plain(app, request), point: place)
        case .hover(let number):
            let (app, element, _) = try control(number)
            guard let frame = element.frame else { throw Problem("It isn't there any more.") }
            return Aim(action: action, app: app, context: plain(app, request), element: element, point: CGPoint(x: frame.midX, y: frame.midY))
        case .open(let name):
            guard let opening = Opening(name, apps: Array(await Desktop.installed.keys), home: .homeDirectory) else { throw Problem("I can't find “\(name)”.") }
            let app = await Desktop.front ?? App(pid: 0, name: "", bundle: "", isBrowser: false, isChromium: false, isElectron: false)
            var aim = Aim(action: action, app: app, context: plain(app, request))
            aim.context.opening = opening
            return aim
        case .menu(let path):
            let app = try await frontApp(), (item, titles) = try menuItem(path, in: app)
            // A launcher can have the keyboard, but the menus belong to the app behind it.
            var aim = try await focused(.menu(titles), request, in: app)
            aim.element = item
            return aim
        case .window(let name, _):
            guard let app = await Desktop.running(named: name) else { return try await aim(.open(name), request) }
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
            // Where it is dropped decides what happens to it.
            let drop = try aimed(action, at: goal, in: other, request)
            aim.context.destination = drop.context.target
            aim.context.terminalProgram = terminalProgram(other, drop.context.target, drop.window)
            aim.end = end
            return aim
        case .point(let number, _):
            let (app, element, _) = try control(number)
            return Aim(action: action, app: app, context: plain(app, request), element: element)
        case .circle, .arrow, .clear, .run:
            let app = await Desktop.front ?? App(pid: 0, name: "", bundle: "", isBrowser: false, isChromium: false, isElectron: false)
            return Aim(action: action, app: app, context: plain(app, request))
        case .look, .say, .ask, .done: throw Problem("That isn't done with hands.")
        }
    }

    private func plain(_ app: App, _ request: Request) -> ActionContext {
        var context = ActionContext(request.origin, said: request.said, app: app.name)
        context.hasSent = sent.contains(request.words.id)
        return context
    }

    /// A control by its number, if it is still the one that had it.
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
        // Asking her own windows through accessibility would make her wait for herself.
        guard let pid = await Desktop.owner(at: point), let app = await Desktop.app(pid) else { throw Problem("There is nothing there.") }
        guard !app.isSamantha else { throw Problem("I don't control my own windows.") }
        guard let element = app.element.element(at: point) else { throw Problem("\(app.name) isn't responding.") }
        return (app, element)
    }

    private func aimed(
        _ action: Action, at element: AXElement, in app: App, _ request: Request, isDouble: Bool = false, point: CGPoint? = nil,
        around: Reading? = nil
    ) throws -> Aim {
        let around = around ?? Reading.around(element), index = around.index(of: element)!, pressed = around.tree.pressed(index)
        var context = context(app, around, request)
        // What is drawn there can't be read, so the gate is told nothing.
        context.target = around.tree.isBlank(pressed) ? nil : around.tree.target(pressed)
        context.defaultButton = nil
        context.focus = app.element.element(kAXFocusedUIElementAttribute).flatMap { focus in
            let chain = Reading.chain(focus)
            return chain.index(of: focus).map(chain.tree.target)
        }
        if isDouble, let file = around.tree.file(index) { context.opening = Opening(file: file) }
        return Aim(action: action, app: app, window: around.window, context: context, element: around.elements[pressed], point: point)
    }

    /// For keys and the clipboard, which go wherever the keyboard is.
    private func focused(_ action: Action, _ request: Request, in owner: App? = nil) async throws -> Aim {
        let app: App
        if let owner { app = owner } else { app = try await keyboardApp() }
        let focus = app.element.element(kAXFocusedUIElementAttribute)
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
            // A dialog without a field can still have a button that Return presses.
            if needsSurroundings, let button = window?.element(kAXDefaultButtonAttribute) {
                let around = Reading.around(button)
                context.defaultButton = around.index(of: button).map(around.tree.target)
            }
        }
        context.terminalProgram = terminalProgram(app, context.focus, window)
        var aim = Aim(action: action, app: app, window: window, context: context, element: focus)
        if isAboutSelection, let focus, context.focus?.isText != true {
            aim.selection = selected(focus)
            let first = aim.selection.first.map { Reading.window($0, focus: nil, limit: 40, within: .milliseconds(100)).tree }
            aim.context.selection = first.map { .init($0.label(0), count: aim.selection.count) }
            if app.name == "Finder", aim.selection.count == 1 { aim.context.opening = first?.file(0).flatMap { Opening(file: $0) } }
        }
        return aim
    }

    func context(_ app: App, _ reading: Reading, _ request: Request) -> ActionContext {
        let window = reading.window ?? window(of: app), title = window?.label ?? ""
        // The focus can be in the toolbar, outside the page.
        let page = app.isBrowser && !reading.tree.hasPage ? window?.firstPage : nil
        var context = ActionContext(request.origin, said: request.said, app: app.name, isBrowser: app.isBrowser, window: title, page: page, tree: reading.tree)
        context.hasSent = sent.contains(request.words.id)
        if !app.isBrowser {
            let isEdited = window?.element(kAXCloseButtonAttribute)?.bool(kAXEditedAttribute) ?? window?.bool(kAXEditedAttribute)
            context.hasUnsavedWork = title.hasPrefix("●") ? true : isEdited
        }
        return context
    }

    func terminalProgram(_ app: App, _ focus: ActionContext.Target?, _ window: AXElement?) -> String? {
        if Terminals.apps.contains(app.bundle) { return Terminals.program(under: app.pid, title: (window ?? self.window(of: app))?.label ?? "") }
        // An editor that doesn't say where the keyboard is could have it in its terminal.
        guard let focus else { return Terminals.isEditor(app.bundle) ? "" : nil }
        // What the terminals inside editors and web pages call themselves.
        return Words.normalized(focus.label).first == "terminal" ? Terminals.program(under: app.pid, title: focus.label) : nil
    }

    /// What is selected in the list that has the keyboard.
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

    // MARK: - Menus

    func menuItem(_ path: [String], in app: App) throws -> (AXElement, [String]) {
        var items = app.element.element(kAXMenuBarAttribute)?.children ?? [], titles: [String] = [], found: AXElement?
        for name in path {
            let wanted = Words.normalized(name), named = items.map { (item: $0, title: $0.label) }
            guard let match = named.first(where: { $0.title == name }) ?? named.first(where: { !wanted.isEmpty && Words.normalized($0.title) == wanted }) else {
                throw Problem(titles.last.map { "I don't see “\(name)” in the \($0) menu." } ?? "\(app.name) has no \(name) menu.")
            }
            titles.append(match.title)
            found = match.item
            items = match.item.children.first { $0.role == kAXMenuRole }?.children ?? []
        }
        guard let found else { throw Problem("That isn't a menu.") }
        if found.bool(kAXEnabledAttribute) == false { throw Problem("“\(titles.last!)” can't be used right now.") }
        return (found, titles)
    }

    private func openMenu(of control: AXElement) async throws -> [AXElement] {
        if control.perform(kAXPressAction) != .success { control.perform(kAXShowMenuAction) }
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(25))
            if let menu = control.children.first(where: { $0.role == kAXMenuRole }), !menu.children.isEmpty { return menu.children }
        }
        throw Problem("Its list didn't open.")
    }

    /// The option as it is on screen. Opens the list to read it, and closes it again.
    private func choice(_ option: String, in control: AXElement) async throws -> (item: AXElement, label: String) {
        let items = try await openMenu(of: control).map { (item: $0, label: $0.label) }
        let wanted = Words.normalized(option)
        let match = items.first { $0.label == option } ?? items.first { !wanted.isEmpty && Words.normalized($0.label) == wanted }
        control.children.first { $0.role == kAXMenuRole }?.perform(kAXCancelAction)
        guard let match else { throw Problem("I don't see “\(option)” in that list.") }
        return match
    }

    // MARK: - Doing

    /// What it read, if that is what was asked for.
    private func carryOut(_ aim: Aim, _ request: Request) async throws -> String? {
        try Task.checkCancellation()
        switch aim.action {
        case .press, .click, .select, .drag, .type(control: _?, _): try await show(aim)
        default: break
        }
        // Whatever was read ahead is out of date now.
        defer { early = nil }
        switch aim.action {
        case .click(_, _, let kind): if let element = aim.element { try await click(element, kind, aim) }
        case .drag: if let start = aim.point, let end = aim.end { await fingers.drag(from: start, to: end) }
        case .press(let number, let kind):
            if let element = aim.element { try await press(element, kind, aim, byNumber: number != nil) }
        case .type(let number, let text):
            if number != nil, let element = aim.element { try await focus(element, aim) } else { try isStillThere(aim) }
            try await insert(text, aim, replacing: number != nil && aim.context.target.map { $0.isText && $0.role != "text area" } == true)
        case .read:
            guard let element = aim.element else { break }
            return Reading.window(element, focus: nil, limit: 6_000, within: .seconds(2)).tree.text(of: 0)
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
            item.perform(kAXPressAction)
        case .scroll(_, let direction, let pixels):
            guard let point = aim.point else { break }
            if await Desktop.pointer != point { await fingers.move(to: point) }
            await fingers.scroll(at: point, direction, pixels: pixels)
        case .hover: if let point = aim.point { await fingers.move(to: point) }
        case .open:
            if let opening = aim.context.opening { try await Desktop.open(opening) }
        case .menu: aim.element?.perform(kAXPressAction)
        case .window(_, let place): try await arrange(aim.app, place)
        case .write: try await write(aim)
        case .wait(let milliseconds): try await Task.sleep(for: .milliseconds(min(milliseconds, 10_000)))
        case .point(_, let label):
            guard let frame = aim.element?.frame else { throw Problem("It isn't there any more.") }
            await teach(.label(label, frame), request)
        case .circle(let x, let y, let radius):
            let middle = try place(x, y)
            await teach(.circle(middle, radius: max(12, (picture?.pointsPerPixel ?? 1) * CGFloat(radius))), request)
        case .arrow(let x, let y, let toX, let toY): await teach(.arrow(try place(x, y), try place(toX, toY)), request)
        case .clear: await endLesson()
        case .run(let command): return try await Shell.run(command)
        case .look, .say, .ask, .done: break
        }
        return nil
    }

    /// A dialog may have opened since it was judged, and would get the key.
    private func isStillThere(_ aim: Aim) throws {
        guard aim.app.element.element(kAXFocusedUIElementAttribute) == aim.element else { throw Problem("The screen just changed, so I stopped.") }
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
                // An app that opens a dialog may not answer until the dialog closes. It was pressed all the same.
                if [.success, .cannotComplete].contains(element.perform(kAXPressAction)) { return }
            } else if element.canSet(kAXSelectedAttribute), element.set(kAXSelectedAttribute, kCFBooleanTrue) == .success {
                // A click would also give the list the keyboard.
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

    /// With the pointer, and only if it lands on what the gate was asked about.
    private func click(_ element: AXElement, _ kind: Action.Click, _ aim: Aim) async throws {
        let name = aim.context.target.map { "“\($0.label)”" } ?? "That"
        for attempt in 0..<3 {
            // The middle of a row can be a button of its own.
            let places = aim.point.map { [$0] } ?? element.frame.map { frame in [0.5, 0.25, 0.75, 0.1].map { CGPoint(x: frame.minX + frame.width * $0, y: frame.midY) } } ?? []
            for point in places {
                guard await Desktop.owner(at: point) == aim.app.pid, let there = aim.app.element.element(at: point), isPart(there, of: element) else { continue }
                return await fingers.click(point, kind)
            }
            // Only a control can be brought into view. A point is where it is.
            guard aim.point == nil else { break }
            if attempt == 0 { _ = await Desktop.bringForward(aim.app); window(of: aim.app)?.perform(kAXRaiseAction) } else { element.perform("AXScrollToVisible") }
            try await Task.sleep(for: .milliseconds(150))
        }
        throw Problem("\(name) is covered or out of view.")
    }

    private func isPart(_ there: AXElement, of element: AXElement) -> Bool {
        if there == element { return true }
        let chain = Reading.chain(there)
        guard let index = chain.index(of: there) else { return false }
        let pressed = chain.tree.pressed(index)
        // A button inside a row is something else than the row.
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

    /// Puts text where the keyboard is, and makes sure it arrived.
    private func insert(_ text: String, _ aim: Aim, replacing: Bool) async throws {
        let field = aim.app.element.element(kAXFocusedUIElementAttribute)
        // A terminal's text is everything it ever showed.
        let isReadable = aim.context.terminalProgram == nil && field?.text != nil
        var before = isReadable ? field?.text ?? "" : ""
        if replacing, !before.isEmpty {
            guard before != text else { return }
            try await key(KeyCombo([.cmd], "a"))
            if text.isEmpty { return try await key(KeyCombo([], "delete")) }
            before = ""
        }
        if text.count <= 400, !text.contains(where: { $0.isNewline || $0 == "\t" }) {
            await fingers.type(text)
            try Task.checkCancellation()
            if isReadable { try await wait(for: "The text didn't arrive.", 800) { Self.holds(field?.text, text, since: before) } }
        } else {
            let lent = await Clipboard.put(text)
            do {
                try await key(KeyCombo([.cmd], "v"))
                // The app reads the clipboard when it gets to it, so it must not change back too soon.
                try await Task.sleep(for: .milliseconds(250))
                if isReadable { try await wait(for: "The text didn't arrive.", 1_000) { Self.holds(field?.text, text, since: before) } }
            } catch {
                await Clipboard.putBack(lent)
                throw error
            }
            await Clipboard.putBack(lent)
        }
    }

    /// Apps change quotes, dashes and spaces as they like, so only letters and numbers are compared.
    static func holds(_ now: String?, _ text: String, since before: String) -> Bool {
        func plain(_ text: String) -> String { String(text.lowercased().filter { $0.isLetter || $0.isNumber }) }
        guard let now else { return false }
        let wanted = plain(text)
        return wanted.isEmpty ? now != before : plain(now).contains(wanted) && now != before
    }

    private func arrange(_ app: App, _ place: Action.Placement) async throws {
        guard let window = window(of: app) else {
            // Opening an app that has no window usually makes one.
            guard place == .front else { throw Problem("\(app.name) has no open window.") }
            return try await Desktop.open(.app(app.name))
        }
        if place == .minimize {
            guard window.set(kAXMinimizedAttribute, kCFBooleanTrue) == .success else { throw Problem("This window can't be minimized.") }
            return
        }
        if window.bool(kAXMinimizedAttribute) == true { window.set(kAXMinimizedAttribute, kCFBooleanFalse) }
        guard await Desktop.bringForward(app) else { throw Problem("\(app.name) didn't come to the front.") }
        guard place != .front else { return }
        guard let area = await Desktop.display(showing: window.frame ?? .zero)?.usable else { return }
        let frame = switch place {
        case .left: CGRect(x: area.minX, y: area.minY, width: (area.width / 2).rounded(), height: area.height)
        case .right: CGRect(x: area.midX.rounded(), y: area.minY, width: (area.width / 2).rounded(), height: area.height)
        default: area
        }
        var origin = frame.origin, size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { return }
        // The size first, so it fits, then the place, and the size again, because some apps cut it off at the old place.
        window.set(kAXSizeAttribute, extent)
        guard window.set(kAXPositionAttribute, position) == .success else { throw Problem("This window can't be moved.") }
        window.set(kAXSizeAttribute, extent)
    }
}
