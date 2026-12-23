import AppKit
import SamanthaControl
import SwiftUI

@MainActor
package final class FaceToFace {
    package enum Showing: Equatable { case nothing, her, window, film, black }

    private static let come = 0.8, turn = 0.45, hide = 0.12, go = 0.18, thinnest: CGFloat = 56, thickest: CGFloat = 90, rim: CGFloat = 8, patience = Duration.milliseconds(600)

    private let scene = FaceScene(), view: (FaceScene) -> FaceView
    private let wall = CAShapeLayer(), veil = CALayer()
    private var back: NSPanel?, front: NSPanel?, sides: [NSPanel] = []
    private var moved: [ShownWindow] = [], doing: Task<Void, Never>?, watching: Task<Void, Never>?, isLost = false, aim: (number: Int, isFull: Bool)?
    package private(set) var window: ShownWindow?, isAllCovered = false, isFading = false, opening = CGRect.zero, place = CGRect.zero
    package private(set) var showing = Showing.nothing { didSet { if showing != oldValue { changed(showing) } } }
    package var changed: (Showing) -> Void = { _ in }
    package var movedWindows: () async -> Void = {}
    package var lost: (ShownWindow) async -> Void = { _ in }
    package var intruded: () async -> Void = {}
    package var accent: String { didSet { if accent != oldValue { dress() } } }

    package init(_ accent: String, _ view: @escaping (FaceScene) -> FaceView) { (self.accent, self.view) = (accent, view) }

    package var isUp: Bool { showing != .nothing }
    package var hasMovedWindows: Bool { !moved.isEmpty }

    package func settled() async { await doing?.value }

    package func comeUp(with window: ShownWindow? = nil) async { if let window { await place(window) } else { await clear() } }
    package func showHer() async { if isUp { await clear() } }
    package func show(_ window: ShownWindow) async { if isUp { await place(window) } }

    private func clear() async {
        guard showing != .her else { return }
        await next(.her) { me in
            try await me.rise(strip: nil)
            try await me.standAlone()
        }
    }

    package func turnBlack() async {
        guard isUp, showing != .black else { return }
        await next(.black) { me in
            me.scene.isBlack = true
            try await me.standAlone()
        }
    }

    private func place(_ window: ShownWindow) async {
        guard ![.window, .film].contains(showing) || window.number != aim?.number || window.isFull != aim?.isFull else { return await settled() }
        aim = (window.number, window.isFull)
        guard !window.isFull else { return await join(window) }
        await next(.window) { me in
            try await me.rise(strip: me.screen.height - me.floor)
            try await me.cover()
            let window = me.moved.first { $0.number == window.number } ?? window
            if !me.moved.contains(where: { $0.number == window.number }) { me.moved.append(window) }
            me.window = window
            await window.comeForward()
            try await window.fit(me.place)
            await me.movedWindows()
            me.putBackdrop(behind: window)
            await me.open((window.now().frame ?? me.place).insetBy(dx: -Self.rim, dy: -Self.rim))
            try await Task.sleep(for: .milliseconds(60))
            me.keepWatch(window)
            try await me.uncover()
            try await me.putBack(except: window)
        }
    }

    package func leave() async {
        guard isUp else { return await settled() }
        await next(.nothing) { me in
            if me.hasMovedWindows {
                try await me.cover(in: Self.hide)
                await me.putBackSoon()
                try await Task.sleep(for: .milliseconds(60))
            }
            try await me.fade(in: Self.go) { _ in 0 }
            me.panels.forEach { $0.close() }
            (me.front, me.back, me.sides, me.window, me.opening, me.isAllCovered, me.scene.isBlack) = (nil, nil, [], nil, .zero, false, false)
        }
    }

    private func join(_ film: ShownWindow) async {
        let strip = max(Self.thinnest, screen.height - film.home.midY - film.home.width * 9 / 32), rest = CGRect(x: 0, y: 0, width: screen.width, height: screen.height - strip)
        let isElsewhere = !CGRect(origin: .zero, size: screen).contains(CGPoint(x: film.home.midX, y: film.home.midY))
        await next(.film) { me in
            if isElsewhere {
                try await me.rise(strip: nil, beside: film)
                try await me.standAlone()
            } else if me.front == nil {
                me.build()
                me.scene.strip = strip
                me.open(rest)
                me.putBackdrop(behind: film)
                try await me.appear()
            } else {
                try await me.rise(strip: strip)
                try await me.cover()
                me.back?.orderOut(nil)
                guard try await me.returnTo(film) else {
                    (me.showing, me.aim) = (.her, nil)
                    return try await me.standAlone()
                }
                me.putBackdrop(behind: film)
                me.open(rest)
                try await me.uncover()
            }
            me.window = film
            me.keepWatch(film)
            try await me.putBack(except: nil)
        }
    }

    private func returnTo(_ film: ShownWindow) async throws -> Bool {
        guard await !film.isOnScreen() else { return true }
        await film.comeForward()
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(100))
            guard await film.isOnScreen() else { continue }
            try await Task.sleep(for: .milliseconds(700))
            return true
        }
        return false
    }

    private func next(_ showing: Showing, _ work: @escaping @MainActor (FaceToFace) async throws -> Void) async {
        watching?.cancel()
        doing?.cancel()
        let before = doing
        self.showing = showing
        let mine = Task { @MainActor in
            await before?.value
            watching?.cancel()
            try? await work(self)
        }
        doing = mine
        await mine.value
    }

    private var panels: [NSPanel] { sides + [front, back].compactMap(\.self) }
    private var screen: CGSize { NSScreen.screens[0].frame.size }
    private var floor: CGFloat { screen.height - max(Self.thickest, NSScreen.screens[0].visibleFrame.minY - NSScreen.screens[0].frame.minY) }

    private func standAlone() async throws {
        try await cover()
        back?.orderOut(nil)
        open(nil)
        window = nil
        try await layOut(nil)
        try await putBack(except: nil)
    }

    private func rise(strip: CGFloat?, beside film: ShownWindow? = nil) async throws {
        scene.isBlack = false
        if front == nil {
            build()
            open(nil)
            scene.strip = strip
        }
        try await appear(beside: film)
        if let strip { try await layOut(strip) }
    }

    private func appear(beside film: ShownWindow? = nil) async throws {
        guard let front else { return }
        let hidden = film.flatMap { film in sides.first { $0.covers(film.home) } }, shown = sides + [front], isNew = !front.isVisible
        guard isNew || shown.contains(where: { $0.alphaValue != ($0 == hidden ? 0 : 1) }) else { return }
        shown.forEach { $0.orderFrontRegardless() }
        try await fade(in: isNew ? Self.come : Self.go) { $0 == hidden ? 0 : 1 }
    }

    private func layOut(_ strip: CGFloat?) async throws {
        guard scene.strip != strip else { return }
        if scene.strip == nil { try await cover() }
        withAnimation(.easeInOut(duration: Self.turn)) { scene.strip = strip }
        try await Task.sleep(for: .seconds(Self.turn))
    }

    private func build() {
        let screens = NSScreen.screens, main = screens[0], size = main.frame.size
        let front = NSPanel(over: main, .clear), content = NSView(frame: CGRect(origin: .zero, size: size)), top = main.frame.maxY - main.visibleFrame.maxY
        back = NSPanel(over: main, .clear)
        back?.collectionBehavior = [.canJoinAllSpaces, .fullScreenNone, .stationary, .ignoresCycle]
        sides = screens.dropFirst().map { NSPanel(over: $0, .clear) }
        self.front = front
        let high = floor - top, wide = min(size.width * 5 / 6, high * 0.9 * 16 / 9).rounded(), tall = (wide * 9 / 16).rounded()
        place = CGRect(x: ((size.width - wide) / 2).rounded(), y: top + ((high - tall) / 2).rounded(), width: wide, height: tall)
        content.wantsLayer = true
        (wall.frame, wall.fillRule, veil.frame, veil.opacity) = (content.bounds, .evenOdd, content.bounds, 0)
        [wall, veil].forEach { content.layer?.addSublayer($0) }
        let words = NSHostingView(rootView: view(scene))
        words.frame = content.bounds
        content.addSubview(words)
        front.contentView = content
        dress()
        panels.forEach { $0.alphaValue = 0 }
    }

    private func putBackdrop(behind window: ShownWindow) {
        guard let front, let back else { return }
        back.level = window.isFull ? front.level : .normal
        back.order(.below, relativeTo: window.isFull ? front.windowNumber : window.number)
    }

    private func dress() {
        let color = Backdrop.color(accent)
        (wall.fillColor, veil.backgroundColor, scene.ground) = (color.cgColor, color.cgColor, Color(nsColor: color))
        (sides + [back].compactMap(\.self)).forEach { $0.backgroundColor = color }
    }

    private func open(_ hole: CGRect?) {
        let path = CGMutablePath()
        path.addRect(wall.bounds)
        if let hole { path.addRect(CGRect(x: hole.minX, y: wall.bounds.height - hole.maxY, width: hole.width, height: hole.height)) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wall.path = path
        if hole == nil { veil.opacity = 0 } else if isAllCovered { veil.opacity = 1 }
        CATransaction.commit()
        (opening, isAllCovered) = (hole ?? .zero, hole == nil || isAllCovered)
    }

    private func cover(in seconds: Double = turn) async throws {
        guard !isAllCovered else { return }
        try await veil(1, in: seconds)
        isAllCovered = true
    }

    private func uncover() async throws {
        isAllCovered = false
        try await veil(0, in: Self.turn)
    }

    private func veil(_ opacity: Float, in seconds: Double) async throws {
        CATransaction.begin()
        CATransaction.setAnimationDuration(seconds)
        veil.opacity = opacity
        CATransaction.commit()
        try await finish(after: seconds) { (veil.presentation() ?? veil).opacity == opacity }
    }

    private func fade(in seconds: Double, to alpha: (NSPanel) -> CGFloat) async throws {
        isFading = true
        defer { isFading = false }
        animate(in: seconds, to: alpha)
        try await finish(after: seconds) { panels.allSatisfy { $0.alphaValue == alpha($0) } }
    }

    private func animate(in seconds: Double, to alpha: (NSPanel) -> CGFloat) {
        NSAnimationContext.runAnimationGroup { context in
            (context.duration, context.timingFunction) = (seconds, CAMediaTimingFunction(name: .easeInEaseOut))
            for panel in panels { panel.animator().alphaValue = alpha(panel) }
        }
    }

    private func finish(after seconds: Double, _ isDone: () -> Bool) async throws {
        try await Task.sleep(for: .seconds(seconds))
        for _ in 0..<100 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(50))
    }

    private func putBack(except shown: ShownWindow?) async throws {
        for window in moved where window.number != shown?.number {
            guard await !window.now().fillsScreen else { continue }
            try await window.goHome()
            moved.removeAll { $0.number == window.number }
            await movedWindows()
        }
    }

    private func putBackSoon() async {
        let work = Task { try await putBack(except: nil) }, late = Task { if (try? await Task.sleep(for: Self.patience)) != nil { work.cancel() } }
        _ = try? await work.value
        late.cancel()
    }

    package func tidy() async {
        await settled()
        guard !isUp, hasMovedWindows else { return }
        await next(.nothing) { me in try await me.putBack(except: nil) }
    }

    private func keepWatch(_ window: ShownWindow) {
        watching = Task {
            await withTaskGroup { group in
                group.addTask { for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didActivateApplicationNotification) { await self.check(window) } }
                group.addTask { while !Task.isCancelled { await self.check(window); try? await Task.sleep(for: .milliseconds(200)) } }
            }
        }
    }

    private func check(_ window: ShownWindow) async {
        let now = await window.now()
        guard !Task.isCancelled, isUp else { return }
        guard now.listed.contains(where: { $0.number == window.number }), now.fillsScreen == (showing == .film) else {
            guard !isLost else { return }
            (isLost, aim) = (true, nil)
            defer { isLost = false }
            try? await cover(in: Self.hide)
            return await lost(window)
        }
        let above = now.listed.filter { $0.layer == 0 }.prefix { $0.number != back?.windowNumber }
        if showing == .window, above.contains(where: { $0.pid != window.app.processIdentifier }) { await intruded() }
    }

    package func pushBack() async {
        guard showing == .window, let window else { return }
        await window.comeForward()
        guard showing == .window, self.window?.number == window.number else { return }
        putBackdrop(behind: window)
    }
}

extension NSPanel {
    fileprivate func covers(_ window: CGRect) -> Bool { frame.contains(CGPoint(x: window.midX, y: NSScreen.screens[0].frame.height - window.midY)) }
}
