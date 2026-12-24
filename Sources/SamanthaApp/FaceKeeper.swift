import AppKit
import SamanthaControl
import SamanthaCore
import SamanthaSession

@MainActor
package final class FaceKeeper {
    package struct Choices {
        var isOn: Bool, after: Double, showsWork: Bool, neverSeen: Set<String>
        package init(isOn: Bool, after: Double, showsWork: Bool, neverSeen: Set<String> = []) { (self.isOn, self.after, self.showsWork, self.neverSeen) = (isOn, after, showsWork, neverSeen) }
    }

    package struct Turn {
        private var isAnswered = false
        package private(set) var isBusy = false, worksSince: ContinuousClock.Instant?
        package init() {}

        package mutating func follow(_ status: Session.Status) -> Bool {
            let isAtRest = !status.isWorking && [.listening, .asleep].contains(status.state)
            let isOver = isBusy && isAtRest || isAnswered && status.state == .thinking
            if isOver { self = Turn() }
            if status.isWorking {
                (worksSince, isAnswered) = (worksSince ?? .now, false)
            } else if worksSince != nil, status.state == .speaking {
                isAnswered = true
            }
            if status.isWorking || [.thinking, .acting].contains(status.state) { isBusy = true }
            return isOver
        }
    }

    private static let quick = Duration.seconds(1), lingers = Duration.seconds(60), opens = Duration.seconds(10)

    private let face: FaceToFace
    private let isAllowed: () -> Bool, choices: () -> Choices
    private var sentAway = ContinuousClock.now - .seconds(86_400), played = ContinuousClock.now
    private var turn = Turn(), isHidden = false, isTold = false
    private var asked: UUID?, before: Int?, opening: Task<Void, Never>?, isPaused = false
    private var film: ShownWindow?, unwanted: pid_t?, pointer: CGPoint?, isAwake = false
    package var hold: (Bool) -> Bool = { _ in false }
    package var tell: (Bool) -> Void = { _ in }
    package var forget: () async -> Void = {}

    package init(_ face: FaceToFace, _ choices: @escaping () -> Choices, isAllowed: @escaping () -> Bool) {
        (self.face, self.choices, self.isAllowed) = (face, choices, isAllowed)
        face.changed = { [weak self] in self?.changed($0) }
        face.movedWindows = { [weak self] in await self?.forget() }
        face.lost = { [weak self] in await self?.lost($0) }
        face.intruded = { [weak self] in await self?.intruded() }
        Task { [weak self] in
            while let self {
                await self.look()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    package var isUp: Bool { face.isUp }
    package var showing: FaceToFace.Showing { face.showing }

    func dress(_ accent: String) { face.accent = accent }

    var needsTime: Bool { face.isUp || face.hasMovedWindows }
    private var neverSeen: Set<String> { choices().neverSeen }
    private var isFree: Bool { face.isUp && face.showing != .black && turn.worksSince == nil && !isHidden && !keepsWindow }
    private var keepsWindow: Bool { asked != nil && (opening != nil || [.window, .film].contains(face.showing)) }

    static func isDue(idle: Double, sentAway: Double, after seconds: Double) -> Bool { min(idle, sentAway) >= seconds }

    package static var idle: Double { CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!) }

    private func look() async {
        guard isAllowed() else { return await face.isUp ? leave() : face.tidy() }
        guard face.isUp else {
            await face.tidy()
            if isDue { await comeUp { isDue } }
            return
        }
        await showWhatPlays()
    }

    private var isDue: Bool { choices().isOn && Self.isDue(idle: Self.idle, sentAway: (.now - sentAway) / .seconds(1), after: choices().after) }

    private func comeUp(if isWanted: () -> Bool) async {
        (isHidden, unwanted) = (false, nil)
        let film = await whatPlays()
        guard !face.isUp, isAllowed(), isWanted() else { return }
        guard hold(true) else { return _ = hold(false) }
        await face.comeUp(with: film)
        film.map(forgetUnlessShown)
    }

    private func forgetUnlessShown(_ film: ShownWindow) {
        if face.showing == .her { (unwanted, self.film) = (film.app.processIdentifier, nil) }
    }

    private func playing() async -> ShownWindow? { await ShownWindow.playing(front: NSWorkspace.shared.frontmostApplication, neverSeen: neverSeen) }
    private func inFront() async -> ShownWindow? { await ShownWindow.now(of: NSWorkspace.shared.frontmostApplication, neverSeen: neverSeen) }

    private func whatPlays() async -> ShownWindow? {
        let playing = await playing()
        if playing?.app.processIdentifier != unwanted { unwanted = nil } else if unwanted != nil { return nil }
        guard let playing else {
            guard let film, film.isFull, await film.stillPlays(), await !film.isOnScreen() else { return nil }
            return film
        }
        (film, played) = (playing, .now)
        return playing
    }

    private func showWhatPlays() async {
        guard isFree else { return }
        let film = await whatPlays()
        guard isFree else { return }
        if let film {
            await face.show(film)
            return forgetUnlessShown(film)
        }
        let isPaused = face.window != nil && face.window?.number == self.film?.number && .now - played < Self.lingers
        if !isPaused { await face.showHer() }
    }

    package func wish(_ wish: FaceWish) async {
        switch wish {
        case .show where !face.isUp:
            let before = sentAway
            await comeUp { before == sentAway }
        case .hide, .goAway: await leave()
        case .show, .justHer:
            (isHidden, unwanted) = (turn.isBusy, nil)
            stopKeeping()
            if !turn.isBusy {
                let playing = await playing() ?? film
                guard face.isUp else { return }
                unwanted = playing?.app.processIdentifier
            }
            await face.showHer()
        case .rest:
            stopKeeping()
            await face.turnBlack()
        }
    }

    package func leave() async {
        sentAway = .now
        film = nil
        stopKeeping()
        await face.leave()
        if !face.isUp { _ = hold(false) }
    }

    package func quit() async {
        await leave()
        await face.tidy()
    }

    private func stopKeeping() {
        pause()
        (asked, before, isPaused) = (nil, nil, false)
    }

    private func pause() {
        isPaused = opening != nil
        opening?.cancel()
        opening = nil
    }

    package func follow(_ status: Session.Status) async {
        let wasAwake = isAwake
        isAwake = status.state != .asleep
        if turn.follow(status) {
            isHidden = false
            await showWhatPlays()
        }
        if isAwake, !wasAwake, face.showing == .black { await face.showHer() }
    }

    package func beforeLooking() async {
        guard face.isUp, let since = turn.worksSince, !isHidden, choices().showsWork, .now - since > Self.quick else { return await face.settled() }
        await showFront()
    }

    package func beforeActing(for request: UserRequest, isArranging: Bool = false) async {
        if face.isUp, !isHidden, request.id != asked {
            stopKeeping()
            if FaceWish.asksToSee(request.order) { (asked, before) = (request.id, await inFront()?.number) }
        } else {
            pause()
        }
        await face.settled()
        if isArranging, face.showing == .window { await face.showHer() }
    }

    package func acted(for request: UserRequest, hasWorked: Bool = true) {
        guard face.isUp, !isHidden, request.id == asked, hasWorked || isPaused else { return }
        pause()
        let since = ContinuousClock.now, before = before
        opening = Task {
            while !Task.isCancelled, .now - since < Self.opens {
                let isLate = .now - since > Self.quick
                if isLate, NSApp.isActive { return await leave() }
                if let front = await inFront(), !Task.isCancelled, isLate || front.number != before || front.isNamed(in: request.order) { await face.show(front) }
                try? await Task.sleep(for: .milliseconds(200))
            }
            if !Task.isCancelled { opening = nil }
        }
    }

    private func showFront() async {
        let front = await inFront()
        guard face.isUp, !isHidden else { return }
        if let front { await face.show(front) } else { await face.showHer() }
    }

    private func intruded() async {
        guard turn.worksSince != nil || opening != nil, let front = NSWorkspace.shared.frontmostApplication, front != face.window?.app else { return await face.pushBack() }
        if !isHidden, opening != nil || choices().showsWork { await showFront() } else { await face.showHer() }
    }

    private func lost(_ window: ShownWindow) async {
        for _ in 0..<10 {
            let now = await ShownWindow.now(of: window.app, neverSeen: neverSeen)
            guard !Task.isCancelled else { return }
            if let now { return await face.show(now) }
            try? await Task.sleep(for: .milliseconds(150))
        }
        if !Task.isCancelled { await face.showHer() }
    }

    private func changed(_ showing: FaceToFace.Showing) {
        if isTold != (showing != .nothing) {
            isTold.toggle()
            tell(isTold)
        }
        if showing == .nothing {
            pointer.map { _ = CGWarpMouseCursorPosition($0) }
            pointer = nil
        } else if showing != .window {
            let screen = CGDisplayBounds(CGMainDisplayID())
            if pointer == nil { pointer = CGEvent(source: nil)?.location }
            CGWarpMouseCursorPosition(CGPoint(x: screen.maxX - 1, y: screen.midY))
        }
    }
}
