import AppKit
import SamanthaControl
import SamanthaCore

struct SearchTrace: Codable {
    struct Look: Codable { let at: Double, fromBefore: Double, fromLast: Double, flat: Double, toEnd: Double }
    struct Read: Codable { let at: Double, took: Double, texts: Int, new: Int, toEnd: Double, isSame: Bool, bars: Int, isLoading: Bool? }

    let name: String, isKeptOut: Bool, isPage: Bool, hangs: Bool, looks: [Look], reads: [Read]
    var wentOnAt: Double?, told: String?
}

@MainActor
enum SearchRecorder {
    private struct Sight: Sendable { let at: Double, shade: Shade }
    private struct Words: Sendable { let at: Double, took: Double, seen: Set<String>, bars: Int, isLoading: Bool? }

    private static var closing: NSRunningApplication?

    static func record(_ options: Options) async throws -> [SearchTrace] {
        let wanted = options.string("only", "").split(separator: ",").map(String.init), length = Double(options.int("seconds", 10)) * 1_000
        let isLive = options.string("live", "") == "true"
        let tag = options.string("tag", ""), proxy = options.string("proxy", "")
        let targets = (isLive ? SearchTarget.unseen : SearchTarget.all).filter { target in wanted.isEmpty || wanted.contains { "\(target.app) \(target.name)".localizedCaseInsensitiveContains($0) } }
        var traces: [SearchTrace] = []
        for target in targets {
            let name = "\(target.app), \(target.name)\(tag.isEmpty ? "" : ", \(tag)")"
            do {
                let trace = try await one(target, name, length, proxy, hangs: options.string("hangs", "") == "true")
                traces.append(trace)
                print(isLive ? trace.live : "  \(name): \(trace.looks.count) pictures, \(trace.reads.count) readings")
            } catch { print("  \(name): left out, \((error as? BenchError)?.description ?? "\(error)")") }
        }
        return traces
    }

    private static func one(_ target: SearchTarget, _ name: String, _ length: Double, _ proxy: String, hangs: Bool) async throws -> SearchTrace {
        let profile = URL.temporaryDirectory.appending(path: "samantha-search-\(UUID())", directoryHint: .isDirectory)
        for _ in 0..<50 where closing?.isTerminated == false { try await Task.sleep(for: .milliseconds(100)) }
        let old = Set(NSWorkspace.shared.runningApplications.filter { $0.localizedName == target.app }.map(\.processIdentifier))
        func mine() -> NSRunningApplication? {
            let running = NSWorkspace.shared.runningApplications.filter { $0.localizedName == target.app && $0.activationPolicy == .regular }
            return running.first { !old.contains($0.processIdentifier) } ?? running.first
        }
        func open(_ link: String?) throws {
            var how = ["-a", target.app]
            if target.isPage, target.app != "Safari", target.app != "Firefox" || mine() == nil {
                let own = target.app == "Firefox" ? ["-profile", profile.path]
                    : ["--user-data-dir=\(profile.path)", "--no-first-run", "--no-default-browser-check"] + (proxy.isEmpty ? [] : ["--proxy-server=127.0.0.1:\(proxy)"])
                how = ["-na", target.app, "--args"] + own
            }
            try AppProbe.shell("/usr/bin/open", how + (link.map { [$0] } ?? []))
        }
        try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: profile) }
        if target.app == "Firefox" {
            guard old.isEmpty else { throw BenchError("your own Firefox is open") }
            let settings = [
                "browser.aboutwelcome.enabled": false, "browser.preonboarding.enabled": false, "datareporting.policy.dataSubmissionEnabled": false,
                "browser.shell.checkDefaultBrowser": false, "termsofuse.bypassNotification": true,
            ]
            try Data(settings.map { "user_pref(\"\($0)\", \($1));" }.joined(separator: "\n").utf8).write(to: profile.appending(path: "user.js"))
        }
        try open(target.home ?? (target.isPage ? "about:blank" : nil))
        try await Task.sleep(for: .seconds(target.isPage ? 5 : 3))
        guard let app = mine() else { throw BenchError("it didn't open") }
        defer {
            if !old.contains(app.processIdentifier) {
                app.terminate()
                closing = app
            }
        }
        app.activate()
        await Computer.wake(app.processIdentifier)
        try await Task.sleep(for: .seconds(1))
        guard NSWorkspace.shared.frontmostApplication?.localizedName == target.app else { throw BenchError("it isn't in front") }

        let before = try await sight(of: app, isPage: target.isPage, since: .now), said = await words(in: app, isPage: target.isPage, since: .now)
        let computer = Computer()
        switch target.start {
        case .link(let link): try open(link)
        case .address(let link):
            for steps in [[.key(KeyCombo([.cmd], "l"))], [.type(control: nil, text: link)], [.key(KeyCombo([], "return"))]] as [[Action]] {
                _ = await computer.settle()
                let outcome = await computer.perform(steps, for: UserRequest("Go to \(link)"))
                guard case .done = outcome else { throw BenchError(EndToEnd.describe(outcome)) }
            }
        case .box(let query, let submits):
            let request = UserRequest("Search for \(query)")
            try await computer.look()
            guard case .text(let list) = await computer.perform([.find("search")], for: request), let box = list.split(separator: "\n").compactMap(AppProbe.box).first else {
                throw BenchError("no search box")
            }
            let steps: [Action] = [.type(control: box, text: query)] + (submits ? [.key(KeyCombo([], "return"))] : [])
            let outcome = await computer.perform(steps, for: request)
            guard case .done = outcome else { throw BenchError(EndToEnd.describe(outcome)) }
        }
        let start = ContinuousClock.now
        let isPage = target.isPage
        let reading = Task.detached {
            var all: [Words] = []
            while start.millisecondsToNow < length {
                all.append(await words(in: app, isPage: isPage, since: start))
                try? await Task.sleep(for: .milliseconds(100))
            }
            return all
        }
        let waiting = Task { (told: await computer.settle(), at: start.millisecondsToNow) }
        var sights: [Sight] = []
        while start.millisecondsToNow < length {
            sights.append(try await sight(of: app, isPage: target.isPage, since: start))
            try await Task.sleep(for: .milliseconds(60))
        }
        let read = await reading.value, went = await waiting.value
        guard let last = sights.last, let end = read.last else { throw BenchError("nothing was recorded") }
        if target.app == "Safari" { await Keys.press(KeyCombo([.cmd], "w"), to: app.processIdentifier) }
        return SearchTrace(
            name: name, isKeptOut: target.isKeptOut, isPage: target.isPage, hangs: hangs,
            looks: sights.enumerated().map { index, now in
                .init(
                    at: now.at, fromBefore: now.shade.change(from: before.shade), fromLast: now.shade.change(from: index == 0 ? before.shade : sights[index - 1].shade),
                    flat: now.shade.flatness(since: before.shade), toEnd: now.shade.change(from: last.shade))
            },
            reads: read.enumerated().map { index, now in
                let fresh = end.seen.subtracting(said.seen), shown = fresh.isEmpty ? 1 : Double(now.seen.intersection(fresh).count) / Double(fresh.count)
                return .init(
                    at: now.at, took: now.took, texts: now.seen.count, new: now.seen.subtracting(said.seen).count, toEnd: shown, isSame: now.seen == (index == 0 ? said : read[index - 1]).seen,
                    bars: now.bars, isLoading: now.isLoading)
            }, wentOnAt: went.at, told: went.told)
    }

    private static func sight(of app: NSRunningApplication, isPage: Bool, since start: ContinuousClock.Instant) async throws -> Sight {
        let at = start.millisecondsToNow, root = AXElement.app(app.processIdentifier)
        let area = (root.element(kAXFocusedWindowAttribute) ?? root.element(kAXMainWindowAttribute))?.frame ?? .zero
        return Sight(at: at, shade: try await ScreenCapture.shade(of: app.processIdentifier, showing: area, isBrowser: isPage))
    }

    private nonisolated static func words(in app: NSRunningApplication, isPage: Bool, since start: ContinuousClock.Instant) async -> Words {
        let at = start.millisecondsToNow, root = AXElement.app(app.processIdentifier)
        guard let window = root.element(kAXFocusedWindowAttribute) ?? root.element(kAXMainWindowAttribute) else { return Words(at: at, took: 0, seen: [], bars: 0, isLoading: nil) }
        let reading = Reading.window(window, focus: nil), nodes = reading.tree.nodes, area = nodes.first?.frame ?? .infinite
        let shown = nodes.filter { area.intersects($0.frame) }
        let page = zip(nodes, reading.elements).first { $0.0.role == "AXWebArea" }?.1
        if page == nil { await Computer.wake(app.processIdentifier) }
        let loaded = page?.bool("AXLoaded"), busy = page?.bool("AXElementBusy")
        return Words(
            at: at, took: start.millisecondsToNow - at, seen: reading.texts(inPage: isPage),
            bars: shown.count { ["AXProgressIndicator", "AXBusyIndicator"].contains($0.role) }, isLoading: page == nil ? nil : loaded == false || busy == true)
    }
}
