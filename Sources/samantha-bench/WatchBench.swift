import AppKit
import ApplicationServices
import Darwin
import SamanthaControl
import SamanthaCore
import SamanthaTesting

@MainActor
enum WatchBench {
    struct Plan {
        let trace: WatchTrace
        let place: String
        var isPage = false
        var isAwake = false

        var name: String {
            "\(trace.kind.about), \(place), \(isPage || trace.kind.isVideo ? "web page" : "native window"), \(isAwake ? "kept awake" : "App Nap allowed")"
        }
    }

    static let ways: [WatchReading] = [.every(1), .every(2), .every(5), .told(lost: 0, net: nil), .told(lost: 0, net: 10)]

    static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }

    static func run(_ options: Options) async throws {
        guard Computer.isAllowed else {
            throw BenchError("Accessibility isn't allowed for SamanthaBench. Turn it on in System Settings, Privacy & Security, Accessibility")
        }
        guard let fixture = Bundle.main.url(forResource: "FixtureApp", withExtension: "app") else {
            throw BenchError("Run this from dist/SamanthaBench.app, made by `make bench-app`")
        }
        guard !isLocked else {
            throw BenchError("The screen is locked. While it is, every app's window list holds only stand-ins with no contents, so there is nothing to read. Unlock it and run again")
        }
        let minutes = Double(options.int("minutes", 24)), seed = UInt64(options.int("seed", 1)), scale = max(0.2, minutes / 24)
        let mix = WatchMix(answer: (60 * scale)...(150 * scale), video: (40 * scale)...(90 * scale), after: 30)
        let folder = URL.temporaryDirectory.appending(path: "samantha-watch", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        print("Displays: \(NSScreen.screens.count). Budget about \(Int(minutes)) minutes")
        let started = Date(), before = ownCPU(), save = options.string("save", "")
        var windows: [LiveWindow] = []
        let only = Set(options.string("rounds", "").split(separator: ",").compactMap { Int($0) }), isShowing = options.string("show", "") == "reads"
        let rounds = try plans(seed, mix)
        for (index, round) in rounds.enumerated() where only.isEmpty || only.contains(index + 1) {
            print("\n== Round \(index + 1): \(round.map(\.name).joined(separator: " + "))")
            var live: [LiveWindow] = []
            for (number, plan) in round.enumerated() {
                let window = try await LiveWindow(plan, fixture: fixture, folder: folder, name: "\(index)-\(number)")
                window.begin()
                live.append(window)
            }
            while live.contains(where: { !$0.isOver }), !live.contains(where: { $0.lockedAt != nil }) { try await Task.sleep(for: .milliseconds(250)) }
            for window in live { window.end() }
            if let locked = live.compactMap(\.lockedAt).min() {
                let rest = rounds.indices.filter { $0 >= index && (only.isEmpty || only.contains($0 + 1)) }.map { "\($0 + 1)" }.joined(separator: ",")
                print(String(format: "\nThe screen locked %.1f s into round \(index + 1). A locked screen shows no window contents, so this round is left out of the summary", locked)
                    + (save.isEmpty ? "" : " and of \(save)") + ". Stopping here. Unlock and run the rest with --rounds \(rest)")
                break
            }
            for window in live { window.report(showing: isShowing) }
            windows += live
            if !save.isEmpty { try JSONEncoder().encode(windows.map(\.recording)).write(to: URL(filePath: save)) }
            if windows.count == live.count, live.allSatisfy({ $0.counts.shown == 0 }) {
                print("\nAccessibility read nothing from FixtureApp. Stopping here")
                break
            }
        }
        summary(windows, wall: Date().timeIntervalSince(started), cpu: ownCPU() - before)
        if !save.isEmpty { print("Saved \(windows.count) recorded windows to \(save). Replay them with `samantha-bench watch-traces --recorded \(save)`") }
    }

    static func plans(_ seed: UInt64, _ mix: WatchMix) throws -> [[Plan]] {
        var round = 0
        func pick(_ kind: WatchTrace.Kind, _ test: (WatchTrace) -> Bool = { _ in true }) throws -> WatchTrace {
            round += 1
            let first = seed &* 7_919 &+ UInt64(round) &* 1_000
            guard let found = (first..<first + 500).lazy.map({ WatchTrace.make(kind, seed: $0, mix: mix) }).first(where: test) else {
                throw BenchError("None of the seeds \(first) to \(first + 499) makes a \(kind) plan with what pick \(round) asks for. Try another --seed")
            }
            return found
        }
        func has(_ trace: WatchTrace, _ test: (WatchLook) -> Bool) -> Bool { trace.reads().contains { $0.look.map(test) ?? false } }
        func longestPause(_ trace: WatchTrace) -> Double {
            let times = trace.frames.map(\.at).filter { $0 <= trace.truth ?? .infinity }
            return zip(times, times.dropFirst()).map { $1 - $0 }.max() ?? 0
        }
        let chat = { (trace: WatchTrace) in trace.app == "Stop button" && longestPause(trace) >= 15 }
        let advert = { (trace: WatchTrace) in has(trace) { $0.player.isAd } }
        let upNext = { (trace: WatchTrace) in trace.frames.contains { if case .shown(let screen) = $0.state { screen.texts.contains("Up next") } else { false } } }
        let trap = { (trace: WatchTrace) in
            trace.frames.contains { frame in
                guard frame.at < trace.truth ?? 0, case .shown(let screen) = frame.state else { return false }
                return screen.texts.contains { $0.contains("until the tests pass") }
            }
        }
        let frozen = { (trace: WatchTrace) in trace.app == "Stop button" && trace.frames.contains { $0.state == .busy } }
        return [
            [
                Plan(trace: try pick(.writer, chat), place: "back"),
                Plan(trace: try pick(.ended) { advert($0) && has($0) { $0.player.isPaused } }, place: "back", isAwake: true),
            ],
            [Plan(trace: try pick(.stamp, chat), place: "covered"), Plan(trace: try pick(.autoplay) { advert($0) && upNext($0) }, place: "covered", isAwake: true)],
            [Plan(trace: try pick(.words) { chat($0) && trap($0) }, place: "minimised"), Plan(trace: try pick(.ended, advert), place: "minimised", isAwake: true)],
            [Plan(trace: try pick(.writer) { $0.app == "terminal" }, place: "hidden"), Plan(trace: try pick(.autoplay) { !upNext($0) }, place: "hidden", isAwake: true)],
            [Plan(trace: try pick(.asks) { $0.app == "Stop button" }, place: "back")],
            [
                Plan(trace: try pick(.closed) { $0.app == "Stop button" }, place: "covered"),
                Plan(trace: try pick(.closed) { $0.app == "Stop button" }, place: "back", isPage: true, isAwake: true),
            ],
            [Plan(trace: try pick(.quits), place: "minimised"), Plan(trace: try pick(.quits), place: "covered", isPage: true, isAwake: true)],
            [Plan(trace: try pick(.paused), place: "covered", isAwake: true)],
            [Plan(trace: try pick(.writer, chat), place: "covered", isPage: true, isAwake: true), Plan(trace: try pick(.writer, chat), place: "back", isAwake: true)],
            [Plan(trace: try pick(.ended, advert), place: "back")],
            [Plan(trace: try pick(.frozen, frozen), place: "back")],
        ]
    }

    static func ownCPU() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
    }

    static func cpu(of pid: pid_t) -> Double? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V2, $0) } }
        guard result == 0 else { return nil }
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        return Double(info.ri_user_time + info.ri_system_time) * Double(base.numer) / Double(base.denom) / 1e9
    }

    static func milliseconds(_ values: [Double]) -> String {
        let timings = Timings(values)
        return values.isEmpty ? "none" : String(format: "%.1f ms typical, %.1f ms slow, %.1f ms worst", timings.typical, timings.slowCase, timings.worst)
    }

    static func summary(_ windows: [LiveWindow], wall: Double, cpu: Double) {
        print("\n== Summary of \(windows.count) watched windows, \(Int(wall / 60)) min \(Int(wall) % 60) s")
        let groups: [(String, Set<WatchTrace.Kind>, [WatchRule])] = [
            ("Working apps", [.writer, .stamp, .frozen], WatchTraceBench.writerRules), ("The user's words", [.words], WatchTraceBench.wordRules + [.signAware(3, otherwise: 45)]),
            ("Questions, closing and quitting", [.asks, .closed, .quits], [.signAware(3, otherwise: 45), .quiet(20)]),
            ("Videos", [.ended, .autoplay, .paused], WatchTraceBench.playerRules + [.quiet(5), .signAware(3, otherwise: 45)]),
        ]
        let header = ["", "right", "typical", "slow", "worst", "false", "missed", "other", "reads/min", "false finishes"]
        for (title, kinds, rules) in groups {
            let chosen = windows.filter { kinds.contains($0.plan.trace.kind) }
            guard !chosen.isEmpty else { continue }
            print("\(title), \(chosen.count) windows")
            let rows = rules.flatMap { rule in
                ways.map { way in WatchTraceBench.row("\(rule), \(way)", chosen.reduce(into: WatchTally()) { $0.merge($1.tally(rule, way)) }) }
            }
            WatchTraceBench.table([header] + rows)
        }
        let span = windows.reduce(0) { $0 + $1.watched }
        print("One read of a window: \(milliseconds(windows.flatMap(\.costs))) wall clock, \(milliseconds(windows.flatMap(\.cpus))) of the watcher's CPU")
        for way in ways {
            let readers = windows.flatMap(\.readers).filter { $0.way == way }
            let busy = readers.reduce(0) { $0 + $1.cpu } / 1_000
            let late = readers.flatMap(\.gaps).map { $0 * 1_000 }
            print(String(format: "  %@: %.3f%% of one core while watching, %.1f reads/min", way.description, span > 0 ? busy / span * 100 : 0, span > 0 ? Double(readers.reduce(0) { $0 + $1.reads }) / span * 60 : 0)
                + (late.isEmpty ? "" : ", its timer late by \(milliseconds(late))"))
        }
        print(String(format: "The whole watcher, all ways at once: %.2f%% of one core over %.0f s", wall > 0 ? cpu / wall * 100 : 0, wall))
    }
}

@MainActor
final class LiveReader {
    let way: WatchReading
    private unowned let window: LiveWindow
    private var judges: [WatchJudge]
    private(set) var verdicts: [(verdict: WatchVerdict, at: Double)?]
    private(set) var reads = 0, cpu = 0.0, gaps: [Double] = []
    private var last = 0.0, tasks: [Task<Void, Never>] = [], pending: Task<Void, Never>?, waking: Task<Void, Never>?

    init(_ way: WatchReading, _ window: LiveWindow, rules: [WatchRule]) {
        (self.way, self.window, judges) = (way, window, rules.map(WatchJudge.init))
        verdicts = Array(repeating: nil, count: rules.count)
    }

    func verdict(_ rule: WatchRule) -> (verdict: WatchVerdict, at: Double)? { judges.firstIndex { $0.rule == rule }.flatMap { verdicts[$0] } }

    func begin() {
        read()
        switch way {
        case .every(let gap):
            tasks.append(Task { [weak self] in
                var before = Date()
                while (try? await Task.sleep(for: .seconds(gap))) != nil, let self {
                    gaps.append(Date().timeIntervalSince(before) - gap)
                    before = Date()
                    read()
                }
            })
        case .told(_, let net?):
            tasks.append(Task { [weak self] in
                while (try? await Task.sleep(for: .seconds(1))) != nil, let self { if window.now - last >= net { read() } }
            })
        case .told: break
        }
    }

    func heard() {
        guard case .told = way, pending == nil else { return }
        pending = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(WatchReading.gather))) != nil else { return }
            self?.pending = nil
            self?.read()
        }
    }

    private func read() {
        let (state, spent, time) = window.look()
        (reads, cpu, last) = (reads + 1, cpu + spent, time)
        let read = WatchRead(state, words: window.plan.trace.words)
        for index in judges.indices where verdicts[index] == nil {
            let verdict = judges[index].see(read, at: time)
            if verdict != .waiting { verdicts[index] = (verdict, time) }
        }
        guard case .told = way else { return }
        waking?.cancel()
        guard let wake = judges.indices.filter({ verdicts[$0] == nil }).compactMap({ judges[$0].wake }).filter({ $0 > time }).min() else { return }
        waking = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(wake - time))) != nil else { return }
            self?.read()
        }
    }

    func stop() {
        for task in tasks + [pending, waking].compactMap({ $0 }) { task.cancel() }
    }
}

@MainActor
final class LiveWindow {
    static let notifications = [
        kAXValueChangedNotification, kAXUIElementDestroyedNotification, kAXCreatedNotification, kAXTitleChangedNotification, kAXLayoutChangedNotification,
        kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification, kAXFocusedUIElementChangedNotification, kAXSelectedTextChangedNotification,
        kAXSelectedChildrenChangedNotification, kAXRowCountChangedNotification, kAXApplicationHiddenNotification, kAXApplicationShownNotification,
        "AXLiveRegionChanged", "AXLiveRegionCreated", "AXLoadComplete", "AXLayoutComplete", "AXElementBusyChanged",
    ]

    let plan: WatchBench.Plan
    let app: NSRunningApplication
    let start: Date
    private let logFile: URL
    private var element: AXElement?
    private var observer: AXObserver?
    private(set) var readers: [LiveReader] = []
    private(set) var recorded: [WatchTrace.Frame] = []
    private(set) var costs: [Double] = [], cpus: [Double] = [], heardAt: [Double] = [], visits: [Double] = []
    private var roles: [String: Int] = [:]
    private(set) var notices: [String: Int] = [:]
    private(set) var counts = (shown: 0, busy: 0, closed: 0, quit: 0, unlisted: 0, cut: 0)
    private(set) var lockedAt: Double?
    private(set) var watched = 0.0
    private var fixtureCPU: Double?, cpuBefore: Double?, marks: [(at: Double, what: String)] = []

    init(_ plan: WatchBench.Plan, fixture: URL, folder: URL, name: String) async throws {
        self.plan = plan
        logFile = folder.appending(path: "\(name).log")
        let planFile = folder.appending(path: "\(name).json")
        try JSONEncoder().encode(plan.trace).write(to: planFile)
        var arguments = ["--log", logFile.path, "--watch", planFile.path, "--place", plan.place] + (plan.isAwake ? ["--awake"] : [])
        if plan.isPage || plan.trace.kind.isVideo {
            let page = folder.appending(path: "\(name).html")
            try WatchPage.html(plan.trace).write(to: page, atomically: true, encoding: .utf8)
            arguments += ["--page", page.path]
        }
        let how = NSWorkspace.OpenConfiguration()
        (how.arguments, how.activates, how.createsNewApplicationInstance, how.addsToRecentItems) = (arguments, false, true, false)
        app = try await NSWorkspace.shared.openApplication(at: fixture, configuration: how)
        var zero: Double?
        for _ in 0..<600 where zero == nil {
            zero = Self.marks(in: logFile).first { $0.what == "frame 0" }?.at
            if zero == nil { try await Task.sleep(for: .milliseconds(25)) }
        }
        guard let zero else {
            app.forceTerminate()
            throw BenchError("FixtureApp didn't start for \(plan.name)")
        }
        start = Date(timeIntervalSince1970: zero)
        cpuBefore = WatchBench.cpu(of: app.processIdentifier)
        for _ in 0..<40 where element == nil {
            element = findWindow()
            if element == nil { try await Task.sleep(for: .milliseconds(100)) }
        }
    }

    var now: Double { Date().timeIntervalSince(start) }

    private static func marks(in file: URL) -> [(at: Double, what: String)] {
        ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let at = Double(parts[0]) else { return nil }
            return (at, String(parts[1]))
        }
    }

    private var unfound = ""

    private func findWindow() -> AXElement? {
        let owner = AXElement.app(app.processIdentifier), listed = owner.elements(kAXWindowsAttribute)
        if let found = listed.first(where: { $0.role == kAXWindowRole && $0.label != "Cover" }) { return found }
        let names = { (list: [AXElement]) in list.map { "\($0.role) \($0.subrole) '\($0.label)'" }.joined(separator: ", ") }
        unfound = "windows [\(names(listed))], children [\(names(owner.elements(kAXChildrenAttribute)))], focused [\(names(owner.element(kAXFocusedWindowAttribute).map { [$0] } ?? []))], main [\(names(owner.element(kAXMainWindowAttribute).map { [$0] } ?? []))]"
        return nil
    }

    func begin() {
        let rules = WatchTraceBench.rules
        readers = WatchBench.ways.map { LiveReader($0, self, rules: rules) }
        var made: AXObserver?
        let callback: AXObserverCallback = { _, _, name, refcon in
            guard let refcon else { return }
            let window = Unmanaged<LiveWindow>.fromOpaque(refcon).takeUnretainedValue()
            MainActor.assumeIsolated { window.heard(name as String) }
        }
        if AXObserverCreate(app.processIdentifier, callback, &made) == .success, let made {
            let target = AXElement.app(app.processIdentifier).raw, me = Unmanaged.passUnretained(self).toOpaque()
            for name in Self.notifications { AXObserverAddNotification(made, target, name as CFString, me) }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(made), .defaultMode)
            observer = made
        }
        for reader in readers { reader.begin() }
    }

    private func heard(_ name: String) {
        notices[name, default: 0] += 1
        heardAt.append(now)
        for reader in readers { reader.heard() }
    }

    func look() -> (state: WatchState, cpu: Double, at: Double) {
        let wall = ContinuousClock.now, before = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        let state = read()
        let spent = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - before) / 1e6
        costs.append(wall.millisecondsToNow)
        cpus.append(spent)
        let time = now
        recorded.append(WatchTrace.Frame(at: time, state: state))
        switch state {
        case .shown: counts.shown += 1
        case .busy: counts.busy += 1
        case .closed: counts.closed += 1
        case .quit: counts.quit += 1
        }
        return (state, spent, time)
    }

    private func read() -> WatchState {
        guard !app.isTerminated else { return .quit }
        guard !WatchBench.isLocked else {
            lockedAt = lockedAt ?? now
            return .busy
        }
        guard let window = element ?? findWindow() else { return .busy }
        element = window
        var role: CFTypeRef?
        switch AXUIElementCopyAttributeValue(window.raw, kAXRoleAttribute as CFString, &role) {
        case .success: break
        case .invalidUIElement: return app.isTerminated ? .quit : .closed
        default: return app.isTerminated ? .quit : .busy
        }
        if !AXElement.app(app.processIdentifier).elements(kAXWindowsAttribute).contains(window) {
            counts.unlisted += 1
            if !app.isHidden { return .closed }
        }
        let tree = Reading.window(window, focus: nil).tree
        visits.append(Double(tree.nodes.count))
        if !tree.isWhole { counts.cut += 1 }
        if roles.isEmpty { roles = tree.nodes.reduce(into: [:]) { $0[$1.role, default: 0] += 1 } }
        var screen = WatchScreen(title: tree.nodes.first?.title ?? "")
        for (index, node) in tree.nodes.enumerated() {
            switch node.role {
            case kAXButtonRole: screen.buttons.append(tree.label(index))
            case kAXStaticTextRole, kAXTextAreaRole, kAXTextFieldRole: if let text = node.value, !text.isEmpty { screen.texts.append(text) }
            case kAXProgressIndicatorRole, kAXBusyIndicatorRole: screen.isBusy = true
            default: break
            }
        }
        return .shown(screen)
    }

    private var frameTimes: [Int: Double] {
        Dictionary(marks.compactMap { mark in mark.what.hasPrefix("frame ") ? Int(mark.what.dropFirst(6)).map { ($0, mark.at - start.timeIntervalSince1970) } : nil }) { first, _ in first }
    }

    private var truthAt: Double? {
        guard let truth = plan.trace.truth, let index = plan.trace.frames.firstIndex(where: { $0.at == truth }) else { return nil }
        return frameTimes[index]
    }

    var isOver: Bool {
        marks = Self.marks(in: logFile)
        let planned = plan.trace.end, tail = planned - (plan.trace.truth ?? plan.trace.frames.last?.at ?? 0), time = now
        if time > planned * 2 + 120 { return true }
        guard time >= planned + 5 else { return false }
        let last = plan.trace.truth == nil ? frameTimes[plan.trace.frames.count - 1] : truthAt
        guard let last else { return app.isTerminated && time >= planned + 15 }
        return time >= last + tail + 5
    }

    func end() {
        watched = now
        for reader in readers { reader.stop() }
        if let observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode) }
        observer = nil
        if let before = cpuBefore, let after = WatchBench.cpu(of: app.processIdentifier) { fixtureCPU = after - before }
        app.forceTerminate()
        marks = Self.marks(in: logFile)
    }

    var recording: WatchTrace {
        var frames: [WatchTrace.Frame] = []
        for frame in recorded.sorted(by: { $0.at < $1.at }) where frame.state != frames.last?.state { frames.append(frame) }
        return WatchTrace(kind: plan.trace.kind, frames: frames, truth: truthAt, end: watched, words: plan.trace.words, app: plan.trace.app)
    }

    func tally(_ rule: WatchRule, _ way: WatchReading) -> WatchTally {
        var tally = WatchTally()
        guard let reader = readers.first(where: { $0.way == way }) else { return tally }
        let trace = recording, found = reader.verdict(rule)
        let run = WatchRun(verdict: found?.verdict ?? .waiting, at: found?.at, reads: reader.reads, span: found?.at ?? watched)
        tally.add(run, trace, trace.reads())
        return tally
    }

    func report(showing: Bool) {
        let times = frameTimes, planned = plan.trace.frames.map(\.at)
        let late = times.compactMap { index, at in planned.indices.contains(index) ? (at - planned[index]) * 1_000 : nil }
        let changes = times.values.filter { $0 >= 0 }
        let followed = changes.filter { change in heardAt.contains { $0 >= change && $0 <= change + 1 } }.count
        print("\(plan.name), app: \(plan.trace.app.isEmpty ? "player" : plan.trace.app)")
        print("  reads: \(counts.shown) shown, \(counts.busy) unanswered, \(counts.closed) closed, \(counts.quit) quit, \(counts.unlisted) not in the app's window list")
        print("  one read: \(WatchBench.milliseconds(costs)); watcher CPU \(WatchBench.milliseconds(cpus))")
        let visited = Timings(visits)
        print(String(format: "  elements per read: %.0f typical, %.0f most, ", visited.typical, visited.worst) + "\(counts.cut) reads cut short by the reader's limits. The first read: " + roles.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        if !unfound.isEmpty { print("  no window found; the app showed \(unfound)") }
        print("  notifications: \(notices.values.reduce(0, +)), \(notices.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
        print("  \(followed) of \(changes.count) changes were followed by a notification within 1 s")
        print("  FixtureApp frames late (App Nap or throttling): \(WatchBench.milliseconds(late))" + (fixtureCPU.map { String(format: ", its CPU %.2f%% of one core", $0 / max(watched, 1) * 100) } ?? ""))
        let shown = marks.filter { !$0.what.hasPrefix("frame") }.map { String(format: "%@ at %.1f s", $0.what, $0.at - start.timeIntervalSince1970) }
        print("  FixtureApp said: \(shown.joined(separator: "; "))")
        let truth = truthAt.map { String(format: "%.1f s, planned %.1f s", $0, plan.trace.truth ?? 0) } ?? "nothing to notice"
        print("  true event: \(truth)")
        let rules: [WatchRule] = switch plan.trace.kind {
        case .ended, .autoplay, .paused, .oddAds: [.player(.all), .player(.replayOrTitle), .player(.unguarded), .quiet(5)]
        case .words: [.words(settled: false), .words(settled: true)]
        default: [.signAware(3, otherwise: 45), .quietIdle(5), .quiet(20)]
        }
        for reader in readers {
            let found = rules.map { rule in
                guard let (verdict, at) = reader.verdict(rule) else { return "\(rule): nothing" }
                let delay = truthAt.map { String(format: "%+.1f s", at - $0) } ?? String(format: "at %.1f s", at)
                return "\(rule): \(verdict == .finished ? "finished" : "\(verdict)") \(delay)"
            }
            print("  \(reader.way) (\(reader.reads) reads): \(found.joined(separator: "; "))")
        }
        guard showing else { return }
        for frame in recording.frames {
            let shown: String = switch frame.state {
            case .shown(let screen): "\(screen.title) | \(screen.buttons.joined(separator: ", ")) | \(screen.texts.suffix(2).joined(separator: " / ").prefix(120))"
            default: "\(frame.state)"
            }
            print(String(format: "    %7.2f  ", frame.at) + shown)
        }
    }
}
