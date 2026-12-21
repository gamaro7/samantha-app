import CoreGraphics
import SamanthaCore
import Synchronization

extension Computer {
    func scrollers(in app: App, isAcross: Bool) async -> [Scroller] {
        let mayRead = !isNeverSeen(app)
        func scroller(at point: CGPoint) -> Scroller { Scroller(at: point, in: app, isAcross: isAcross, mayRead: mayRead) }
        let pointed = await Desktop.pointer(over: app).map(scroller).flatMap { $0.mayScroll ? $0 : nil }
        guard pointed?.hasBar != true, let window = window(of: app), let frame = window.frame else { return [pointed].compactMap(\.self) }
        let middle = scroller(at: CGPoint(x: frame.midX, y: frame.midY))
        let places = mayRead ? window.scrollAreas.map { Scroller(at: $0.middle, in: app, isAcross: isAcross, from: $0.area) } : []
        var main = places.first(where: \.hasBar) ?? places.first(where: \.isKnown)
        if let pointed, main?.isSame(as: pointed) == true { main = nil }
        let found = pointed?.isKnown == true ? [pointed, main] : [main, pointed]
        return found.compactMap(\.self) + (main == nil && pointed?.isKnown != true && middle.mayScroll ? [middle] : [])
    }

    func glide(_ glide: Glide, over scrollers: [Scroller], in app: App) async throws {
        var isMeasured = false
        for scroller in scrollers {
            if await Desktop.pointer != scroller.point { await fingers.move(to: scroller.point) }
            guard let hasMoved = try await Flow(glide, over: scroller, in: app, mayRead: !isNeverSeen(app), by: fingers).run() else { continue }
            if hasMoved { return }
            isMeasured = true
        }
        throw Problem(isMeasured ? "Nothing moves that way there, so it may be at its end." : "I can't tell how long that is, so tell me when to stop instead.")
    }
}

final class Flow: Sendable {
    private static let tick = Duration.nanoseconds(8_333_333), glance = Duration.milliseconds(100), patience = Duration.milliseconds(700), longWait = Duration.seconds(2.5), blind = Duration.seconds(180)

    private let glide: Glide, scroller: Scroller, app: App, mayRead: Bool, fingers: Fingers
    private let stride: Mutex<Stride>

    init(_ glide: Glide, over scroller: Scroller, in app: App, mayRead: Bool, by fingers: Fingers) {
        (self.glide, self.scroller, self.app, self.mayRead, self.fingers) = (glide, scroller, app, mayRead, fingers)
        stride = Mutex(Stride(speed: Double(glide.speed ?? Glide.Pace.fast.speed), isForward: glide.direction.isForward, target: glide.goal == nil ? nil : 0))
    }

    func run() async throws -> Bool? {
        try await withThrowingTaskGroup(of: Bool?.self) { group in
            group.addTask { try await self.turn() }
            group.addTask { if let goal = self.glide.goal { try await self.watch(for: goal / 100) } else { try await self.watch() } }
            defer { group.cancelAll() }
            return try await group.next() ?? nil
        }
    }

    private func turn() async throws -> Never {
        var last = ContinuousClock.now, next = last
        while true {
            next = max(next + Self.tick, last)
            try await Task.sleep(until: next, tolerance: .zero)
            let now = ContinuousClock.now, step = stride.withLock { $0.step(after: (now - last).milliseconds) }
            last = now
            if step != 0 { await fingers.wheel(step, isAcross: scroller.isAcross, at: scroller.point) }
        }
    }

    private func watch() async throws -> Bool {
        var scroller = scroller, hasMoved = false, moved = ContinuousClock.now
        if mayRead { scroller.mark() }
        var seen = scroller.seen()
        while .now - moved < Self.blind {
            try await Task.sleep(for: Self.glance)
            let now = scroller.seen()
            if now != seen { (hasMoved, moved) = (true, .now) } else if mayRead {
                scroller.mark()
                if .now - moved > Self.patience {
                    let changes = hasMoved && scroller.hasBar ? false : try await pictureChanges()
                    if changes { hasMoved = true } else if !hasMoved { return false } else if .now - moved > Self.longWait { return true }
                }
            }
            seen = scroller.seen()
        }
        return hasMoved
    }

    private func pictureChanges() async throws -> Bool {
        func shade() async throws -> Shade { try await ScreenCapture.shade(of: app.pid, showing: app.element.element("AXFocusedWindow")?.frame ?? .zero, isBrowser: app.isBrowser) }
        guard ScreenCapture.isAllowed, let first = try? await shade() else { return true }
        try await Task.sleep(for: .milliseconds(500))
        return try await shade().change(from: first) > 0.002
    }

    private func watch(for goal: Double) async throws -> Bool? {
        var isMeasured = false
        for extent in mayRead ? try await scroller.extents() : AnyIterator({ nil }) {
            if try await reaches(goal, of: extent) { return true }
            isMeasured = true
        }
        return isMeasured ? false : nil
    }

    private func reaches(_ goal: Double, of extent: Scroller.Extent) async throws -> Bool {
        guard let start = extent.share else { return false }
        let before = stride.withLock { $0.sent }
        var approach = Approach(to: goal, from: start, length: extent.length), last = ContinuousClock.now
        while let share = extent.share {
            let now = ContinuousClock.now, time = (now - last).milliseconds
            last = now
            let end = stride.withLock { stride in
                let end = approach.look(at: share, sent: stride.sent - before, after: time)
                stride.target = before + approach.target
                if glide.speed == nil { stride.speed = approach.briskly }
                return end
            }
            switch end {
            case .there: return true
            case .stuck: return false
            case .missed: throw Problem("I couldn't stop at that place, so tell me when to stop instead.")
            case nil: try await Task.sleep(for: .milliseconds(16))
            }
        }
        return false
    }
}
