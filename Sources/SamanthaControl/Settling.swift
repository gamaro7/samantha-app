import AppKit
import SamanthaCore

extension Computer {
    struct Expected: Sendable {
        let hope: Readiness.Hope, app: pid_t, before: Shade, texts: Set<String>?
    }

    static func hope(_ aim: Aim) -> Readiness.Hope? {
        let target = aim.context.target ?? aim.context.focus
        switch aim.action {
        case .open: return .sure
        case .type: return target?.role == "search field" ? .sure : nil
        case .key(let combo):
            guard ["return", "enter"].contains(combo.key) else { return combo.modifiers.contains(.cmd) ? .maybe : nil }
            return aim.app.isBrowser && target?.isText == true && target?.isWeb == false || target?.role == "search field" ? .sure : .maybe
        case .press(_, let kind), .click(_, _, let kind): return kind == .right ? nil : .maybe
        case .select, .menu: return .maybe
        default: return nil
        }
    }

    func expect(_ aim: Aim, _ request: Request) async {
        guard request.origin == .ai, aim.action.acts else { return }
        expected = nil
        guard let hope = Self.hope(aim), let (app, before) = try? await sight() else { return }
        expected = Expected(hope: hope, app: app.pid, before: before, texts: shown?.app == app ? shown?.reading.texts(inPage: app.isBrowser) : nil)
    }

    public func settle() async -> String? {
        guard let expected else { return nil }
        let start = ContinuousClock.now
        var readiness = Readiness(expected.hope), last = expected.before, lastApp = expected.app, read: (reading: Reading?, at: Double)?
        while !Task.isCancelled, let (app, now) = try? await sight() {
            func change(from other: Shade, of owner: pid_t) -> Double { owner == app.pid ? now.change(from: other) : 1 }
            let sight = Readiness.Sight(
                at: start.millisecondsToNow, fromBefore: change(from: expected.before, of: expected.app), fromLast: change(from: last, of: lastApp),
                flatness: now.flatness(since: expected.app == app.pid ? expected.before : nil))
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
                }, isLoading: { reading()?.isLoading(app, $0) ?? true })
            if let text = Self.told(verdict) { return text }
            if verdict != .wait { break }
            (last, lastApp) = (now, app.pid)
            try? await Task.sleep(for: .milliseconds(60))
        }
        self.expected = nil
        return nil
    }

    private static func told(_ verdict: Readiness.Verdict) -> String? {
        switch verdict {
        case .wait, .ready: nil
        case .partial: "The page is still loading. If what you need isn't there yet, wait and look again."
        case .unchanged: "Nothing on the screen has changed yet after that step. If something should come, wait and look again."
        case .empty: "The window is still almost empty after that step. If something should come, wait and look again."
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
        return Set(shown.flatMap { [nodes[$0].title, nodes[$0].description, nodes[$0].value ?? ""] }.filter { !$0.isEmpty })
    }

    func isLoading(_ app: App, _ sight: Readiness.Sight) -> Bool {
        let nodes = tree.nodes, page = nodes.firstIndex { $0.role == "AXWebArea" }.map { elements[$0] }
        if let page, page.bool("AXLoaded") == false || page.bool("AXElementBusy") == true { return true }
        return sight.hasChanged && app.isBrowser && page == nil || sight.isBlank && nodes.contains { ["AXProgressIndicator", "AXBusyIndicator"].contains($0.role) }
    }
}
