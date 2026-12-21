import AppKit
import SamanthaCore

extension Computer {
    struct Expected: Sendable {
        let hope: Readiness.Hope, request: Request, app: pid_t, before: Shade, texts: Set<String>?, visit: Visit?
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
        case (.open, .website(let url)?): address = url.absoluteString
        case (.key, _) where Self.isAddressBar(aim) && Self.hope(aim) == .sure:
            let text = (aim.context.target ?? aim.context.focus)?.value ?? ""
            address = if case .website(let url)? = Opening(text) { url.absoluteString } else { nil }
        default: return nil
        }
        return Visit(address: address, before: aim.app.isBrowser ? window(of: aim.app)?.firstPage : nil)
    }

    func expect(_ aim: Aim, _ request: Request) async {
        guard request.origin == .ai, aim.action.acts else { return }
        let last = expected?.visit?.address, visit = visit(aim)
        expected = nil
        guard let hope = Self.hope(aim), let (app, before) = try? await sight() else { return }
        expected = Expected(hope: hope, request: request, app: app.pid, before: before, texts: shown?.app == app ? shown?.reading.texts(inPage: app.isBrowser) : nil, visit: visit, isReloaded: last != nil && last == visit?.address)
    }

    public func settle() async -> String? {
        guard let expected else { return nil }
        var verdict = await verdict(on: expected), stage = await stage(of: expected.visit)
        if verdict == .loading, stage == .there, !expected.isReloaded, await reload(expected) {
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
        guard let visit, let app = try? await frontApp(), app.isBrowser, let (page, bar) = window(of: app)?.tab else { return .unknown }
        if page == nil { Self.wake(app) }
        return visit.stage(page: page, bar: bar?.text)
    }

    private func verdict(on expected: Expected) async -> Readiness.Verdict {
        let start = ContinuousClock.now
        var readiness = Readiness(expected.hope), last = expected.before, lastApp = expected.app, read: (reading: Reading?, at: Double)?
        while !Task.isCancelled, let (app, now) = try? await sight() {
            func change(from other: Shade, of owner: pid_t) -> Double { owner == app.pid ? now.change(from: other) : 1 }
            let sight = Readiness.Sight(
                at: start.millisecondsToNow, fromBefore: change(from: expected.before, of: expected.app), fromLast: change(from: last, of: lastApp),
                flatness: now.flatness(since: expected.app == app.pid ? expected.before : nil),
                isOnItsWay: await stage(of: expected.visit) == .onItsWay)
            func reading() -> Reading? {
                if let read, start.millisecondsToNow - read.at < 400 { return read.reading }
                let now = window(of: app).map { Reading.window($0, focus: nil) }
                read = (now, start.millisecondsToNow)
                return now
            }
            let verdict = readiness.judge(
                sight,
                hasNewText: {
                    guard let before = expected.texts, let now = reading()?.texts(inPage: app.isBrowser) else { return false }
                    return now.symmetricDifference(before).count >= Readiness.newText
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

    private func sight() async throws -> (App, Shade) {
        let app = try await frontApp()
        guard !isNeverSeen(app) else { throw Self.neverLooked(app) }
        return (app, try await ScreenCapture.shade(of: app.pid, showing: window(of: app)?.frame ?? .zero, isBrowser: app.isBrowser))
    }
}

extension Reading {
    package func texts(inPage: Bool) -> Set<String> {
        let nodes = tree.nodes, area = nodes.first?.frame ?? .infinite
        let shown = nodes.indices.filter { area.intersects(nodes[$0].frame) && (!inPage || tree.isWeb($0)) }
        return Set(shown.flatMap { nodes[$0].words })
    }

    func isLoading(_ app: App, _ sight: Readiness.Sight, isNew: Bool) -> Bool {
        let nodes = tree.nodes, page = nodes.firstIndex { $0.role == "AXWebArea" }.map { elements[$0] }
        if let page, page.bool("AXLoaded") == false || page.bool("AXElementBusy") == true { return true }
        if isNew, sight.isBlank, !nodes.indices.contains(where: { nodes[$0].role != "AXWebArea" && !nodes[$0].words.isEmpty && tree.isWeb($0) }) { return true }
        return sight.hasChanged && app.isBrowser && page == nil || sight.isBlank && nodes.contains { ["AXProgressIndicator", "AXBusyIndicator"].contains($0.role) }
    }
}

extension ScreenTree.Node {
    fileprivate var words: [String] { [title, description, value ?? ""].filter { !$0.isEmpty } }
}
