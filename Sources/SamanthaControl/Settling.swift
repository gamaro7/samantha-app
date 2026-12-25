import AppKit
import SamanthaCore

extension Computer {
    struct Expected: Sendable {
        let hope: Readiness.Hope, request: Request, app: pid_t, before: Shade, sights: Sights?, visit: Visit?, asked: Asked?
        var isReloaded: Bool
    }

    static func hope(_ aim: Aim) -> Readiness.Hope? {
        let target = aim.context.target ?? aim.context.focus
        switch aim.action {
        case .open: return .sure
        case .type: return target?.role == "search field" ? .sure : nil
        case .key(let combo):
            guard ["return", "enter"].contains(combo.key) else { return combo.modifiers.contains(.cmd) ? .maybe : nil }
            return isAddressBar(aim) || target?.role == "search field" ? .sure : .maybe
        case .press(_, let kind), .click(_, _, let kind): return kind == .right ? nil : .maybe
        case .select, .menu: return .maybe
        default: return nil
        }
    }

    private func visit(_ aim: Aim) -> Visit? {
        let address: String?
        switch (aim.action, aim.context.opening) {
        case (.press, _), (.click, _):
            return aim.app.isBrowser ? aim.element?.link.flatMap { Visit(link: $0, from: window(of: aim.app)?.tab.page) } : nil
        case (.open, .website(let url)?): address = url.absoluteString
        case (.key, _) where Self.isAddressBar(aim) && Self.hope(aim) == .sure:
            let text = (aim.context.target ?? aim.context.focus)?.value ?? ""
            address = if case .website(let url)? = Opening(text) { url.absoluteString } else { nil }
        default: return nil
        }
        return Visit(address: address, before: aim.app.isBrowser ? window(of: aim.app)?.tab.page : nil)
    }

    func expect(_ aim: Aim, _ request: Request) async {
        guard request.origin == .ai, aim.action.acts else { return }
        let last = expected?.visit?.address, visit = visit(aim), asked = visit == nil ? await asked(aim) : nil
        expected = nil
        let isShownOld = isShownOld
        self.isShownOld = true
        guard let hope = Self.hope(aim), let (app, before) = await steadySight(awaitsWindow: false) else { return }
        let reading = asked != nil && isShownOld ? window(of: app).map { Reading.window($0, focus: nil) } : shown?.app == app ? shown?.reading : nil
        expected = Expected(hope: hope, request: request, app: app.pid, before: before, sights: reading.map { Sights($0.tree, isBrowser: app.isBrowser) }, visit: visit, asked: asked, isReloaded: last != nil && last == visit?.address)
    }

    public func settle() async -> String? {
        guard let expected else { return nil }
        var verdict = await verdict(on: expected), stage = await stage(of: expected.visit)
        if verdict == .loading, stage == .there, expected.visit?.isByLink == false, !expected.isReloaded, await reload(expected) {
            (verdict, stage) = (await self.verdict(on: expected), .there)
        }
        let told = told(verdict, isOnItsWay: stage == .onItsWay)
        if told == nil { self.expected = nil }
        return told
    }

    private func reload(_ expected: Expected) async -> Bool {
        guard let app = try? await frontApp(), app.isBrowser else { return false }
        let bar = window(of: app)?.tab.bar, isPart = bar?.text?.contains("#") != false
        if !isPart { _ = bar?.set(kAXFocusedAttribute, kCFBooleanTrue) }
        let outcome = await run([.key(isPart ? KeyCombo([.cmd], "r") : KeyCombo([], "return"))], expected.request)
        self.expected = expected
        guard case .done = outcome else { return false }
        self.expected?.isReloaded = true
        return !Task.isCancelled
    }

    private func stage(of visit: Visit?) async -> Visit.Stage {
        guard let visit, let app = try? await frontApp(), app.isBrowser, let tab = window(of: app)?.tab else { return .unknown }
        let page = tab.page
        if page == nil { Self.wake(app) }
        return visit.stage(page: page, bar: tab.bar?.text)
    }

    private func coming(_ expected: Expected, _ app: App, _ shade: Shade) async -> Readiness.Coming? {
        if await stage(of: expected.visit) == .onItsWay { return .page }
        guard let asked = expected.asked, app.pid == expected.app, let tab = window(of: app)?.tab else { return nil }
        guard tab.page ?? asked.page == asked.page else { return .answer }
        return asked.isLoading(tab.shownButtons) { shade.looksDifferent(from: expected.before, at: $0) } ? .loading : .answer
    }

    private func verdict(on expected: Expected) async -> Readiness.Verdict {
        let start = ContinuousClock.now
        var readiness = Readiness(expected.hope), last = expected.before, lastApp = expected.app, read: (reading: Reading?, at: Double)?
        while !Task.isCancelled, let (app, now) = await steadySight(awaitsWindow: true) {
            func change(from other: Shade, of owner: pid_t) -> Double { owner == app.pid ? now.change(from: other) : 1 }
            func reading() -> Reading? {
                if let read, start.millisecondsToNow - read.at < 400 { return read.reading }
                let now = window(of: app).map { Reading.window($0, focus: nil) }
                read = (now, start.millisecondsToNow)
                return now
            }
            func sights() -> Sights? { reading().map { Sights($0.tree, isBrowser: app.isBrowser) } }
            let flatness = now.flatness(since: expected.app == app.pid ? expected.before : nil)
            let sight = Readiness.Sight(
                at: start.millisecondsToNow, fromBefore: change(from: expected.before, of: expected.app), fromLast: change(from: last, of: lastApp),
                flatness: flatness >= Readiness.blank && sights()?.isFilled(since: expected.sights, after: expected.hope) == true ? 0 : flatness,
                coming: await coming(expected, app, now))
            let verdict = readiness.judge(
                sight,
                hasNewText: {
                    guard let before = expected.sights, let now = sights() else { return false }
                    return expected.visit?.isByLink == true || expected.asked != nil ? now.isNews(since: before) : now.texts.symmetricDifference(before.texts).count >= Readiness.newText
                }, isLoading: { reading()?.isLoading(app, $0, isNew: expected.visit != nil) ?? true })
            if verdict != .wait { return verdict }
            (last, lastApp) = (now, app.pid)
            try? await Task.sleep(for: .milliseconds(60))
        }
        return .ready
    }

    private func told(_ verdict: Readiness.Verdict, isOnItsWay: Bool) -> String? {
        switch verdict {
        case .wait, .ready: nil
        case .partial: "The page is still loading. If what you need isn't there yet, wait and look again."
        case .unchanged: "Nothing on the screen has changed yet after that step. If something should come, wait and look again."
        case .empty: "The window is still almost empty after that step. If something should come, wait and look again."
        case .loading where expected?.isReloaded == true:
            "The page is still empty, and loading it once more didn't help, so the site or the connection may be down. Wait and look again once, then tell the user."
        case .loading where isOnItsWay: "The page hasn't come after 10 seconds. If no download started instead, open the same address once more."
        case .loading: "It is still loading after 10 seconds, so the connection may be slow or down. Wait and look again once, then tell the user."
        }
    }

    private func steadySight(awaitsWindow: Bool) async -> (App, Shade)? {
        for _ in 0..<15 {
            if let seen = try? await sight() { return seen }
            guard let app = try? await frontApp(), !isNeverSeen(app), awaitsWindow || window(of: app) != nil else { return nil }
            guard (try? await Task.sleep(for: .milliseconds(60))) != nil else { return nil }
        }
        return nil
    }

    private func sight() async throws -> (App, Shade) {
        let app = try await frontApp()
        guard !isNeverSeen(app) else { throw Self.neverLooked(app) }
        return (app, try await ScreenCapture.shade(of: app.pid, showing: window(of: app)?.frame ?? .zero, isBrowser: app.isBrowser))
    }
}

package struct Sights: Sendable {
    package let texts: Set<String>
    private let outsideFields: Set<String>, controlsAround: Int, isAsking: Bool

    package init(_ tree: ScreenTree, isBrowser: Bool) {
        let nodes = tree.nodes, area = nodes.first?.frame ?? .infinite, inside = isBrowser ? nodes.indices.filter(tree.isWeb) : Array(nodes.indices)
        let seen = inside.filter { area.intersects(nodes[$0].frame) }
        texts = Set(seen.flatMap { nodes[$0].words })
        outsideFields = Set(seen.filter { !tree.isInField($0) }.flatMap { nodes[$0].words })
        controlsAround = Set(nodes.indices).subtracting(inside).count(where: tree.isControl)
        isAsking = nodes.dropFirst().contains(where: \.isDialog)
    }

    func isFilled(since before: Sights?, after hope: Readiness.Hope) -> Bool {
        isAsking || hope == .maybe && texts.count >= max(1, min(before?.texts.count ?? .max, Readiness.newText))
    }

    func isNews(since before: Sights) -> Bool { outsideFields != before.outsideFields || controlsAround > before.controlsAround }
}

extension Reading {
    func isLoading(_ app: App, _ sight: Readiness.Sight, isNew: Bool) -> Bool {
        let nodes = tree.nodes, page = nodes.firstIndex { $0.role == "AXWebArea" }.map { elements[$0] }
        if page?.isStillLoading == true { return true }
        if isNew, sight.isBlank, !nodes.indices.contains(where: { nodes[$0].role != "AXWebArea" && !nodes[$0].words.isEmpty && tree.isWeb($0) }) { return true }
        return sight.hasChanged && tree.isWithoutItsPage(isBrowser: app.isBrowser) || sight.isBlank && nodes.contains { ["AXProgressIndicator", "AXBusyIndicator"].contains($0.role) }
    }
}

extension ScreenTree {
    func isWithoutItsPage(isBrowser: Bool) -> Bool { isBrowser && !hasPage && !nodes.contains(where: \.isDialog) }
}

extension AXElement {
    var isStillLoading: Bool { bool("AXLoaded") == false || bool("AXElementBusy") == true }
    var link: URL? { sequence(first: self, next: \.parent).prefix(3).first { $0.role == "AXLink" }?.value(kAXURLAttribute) as? URL }
}

extension ScreenTree.Node {
    fileprivate var words: [String] { [title, description, value ?? ""].filter { !$0.isEmpty } }
}
