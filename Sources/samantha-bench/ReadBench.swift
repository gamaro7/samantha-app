import AppKit
import ApplicationServices
import SamanthaControl
import SamanthaCore

@MainActor
enum ReadBench {
    struct Measure {
        var elements = 0, depth = 0, isWhole = true, hasPage = false
        var seconds = 0.0, growth = 0.0, appCPU = 0.0, late = 0.0, after = 0.0
    }

    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        let runs = options.int("runs", 3), scene = options.string("scene", "")
        print("Low Power Mode \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off"), \(runs) runs")
        if scene.isEmpty { return await apps(runs) }
        if scene == "steps" { return try await StepReadBench.run(options, runs) }
        try await worst(scene, options, runs)
    }

    static func apps(_ runs: Int) async {
        let hidden = ScreenCapture.passwordManagerApps.flatMap(\.bundles)
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != getpid() {
            let name = app.bundleURL?.deletingPathExtension().lastPathComponent ?? app.localizedName ?? "An app", bundle = app.bundleIdentifier ?? ""
            guard !bundle.hasPrefix(EndToEnd.Fixture.identifier) else { continue }
            guard !hidden.contains(where: { ScreenCapture.belongs(bundle, to: $0) }) else {
                print("\(name): a password manager, never read")
                continue
            }
            let element = AXElement.app(app.processIdentifier)
            guard let window = element.element(kAXFocusedWindowAttribute) ?? element.element(kAXMainWindowAttribute)
                ?? element.elements(kAXWindowsAttribute).max(by: { area($0) < area($1) })
            else {
                print("\(name): no window")
                continue
            }
            var measures: [Measure] = []
            for _ in 0..<runs { measures.append(await measure(window, of: app.processIdentifier)) }
            show(name, measures)
        }
    }

    static func worst(_ scene: String, _ options: Options, _ runs: Int) async throws {
        let count = options.int("count", scene == "frozen" ? 20_000 : 4_000)
        var arguments = ["--shape", ["slow", "frozen"].contains(scene) ? "wide" : scene, "--count", "\(count)"]
        if scene == "slow" { arguments += ["--delay", options.string("delay", "100-200")] }
        let fixture = try await EndToEnd.Fixture(scene: "heavy", arguments: arguments, inFront: false)
        defer { fixture.end() }
        let pid = fixture.app.processIdentifier
        guard let window = AXElement.app(pid).elements(kAXWindowsAttribute).first else { throw BenchError("The heavy scene shows no window") }
        let name = "\(scene), \(count)"
        switch scene {
        case "frozen":
            for _ in 0..<runs {
                await fixture.tell("freeze 8")
                let before = await measure(window, of: pid)
                print(String(format: "Frozen before the read: stopped after %.2f s, %d elements, %@", before.seconds, before.elements, before.isWhole ? "whole" : "not whole"))
                _ = await fixture.saw("thawed", within: .seconds(12))
                fixture.forget()
                let freezing = Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    DistributedNotificationCenter.default().postNotificationName(.init("samantha.fixture"), object: "freeze 8", deliverImmediately: true)
                }
                let during = await measure(window, of: pid)
                await freezing.value
                print(String(format: "Frozen 0.5 s into the read: stopped %.2f s after the freeze, %d elements, %@", during.seconds - 0.5, during.elements, during.isWhole ? "whole" : "not whole"))
                _ = await fixture.saw("thawed", within: .seconds(12))
                fixture.forget()
            }
        case "endless":
            let seconds = options.int("seconds", 20)
            var measures: [Measure] = []
            for _ in 0..<runs { measures.append(await measure(window, of: pid, stopAfter: .seconds(seconds))) }
            show("\(scene), stopped after \(seconds) s", measures)
            for measure in measures { print(String(format: "  returned %.2f s after the stop, %.0f elements a second", measure.seconds - Double(seconds), Double(measure.elements) / Double(seconds))) }
        default:
            let focus = scene == "slow" ? try timeCalls(in: window) : nil
            var measures: [Measure] = []
            for _ in 0..<runs { measures.append(await measure(window, focus: focus, of: pid)) }
            show(name, measures)
            let stopAt = Duration.seconds(scene == "slow" ? 3 : 1), stopped = await measure(window, focus: focus, of: pid, stopAfter: stopAt)
            let late = stopped.seconds - stopAt / .seconds(1)
            print(late < 0 ? "Stopped \(stopAt) in: the read had already finished" : String(format: "Stopped %.0f s in: returned %.2f s later, %d elements, %@", stopAt / .seconds(1), late, stopped.elements, stopped.isWhole ? "whole" : "not whole"))
        }
        print("FixtureApp \(fixture.isRunning ? "still running" : "is gone")")
    }

    static func timeCalls(in window: AXElement) throws -> AXElement {
        guard let first = window.firstDescendant(where: { $0.role == kAXStaticTextRole && $0.text?.hasPrefix("Step") == true }),
            let leaves = first.element(kAXParentAttribute)?.elements(kAXChildrenAttribute).dropFirst().prefix(5), leaves.count == 5
        else { throw BenchError("The slow scene shows no texts") }
        func one(_ leaf: AXElement, _ attribute: String) -> AXError {
            var result: CFTypeRef?
            return AXUIElementCopyAttributeValue(leaf.raw, attribute as CFString, &result)
        }
        let calls: [(String, (AXElement) -> AXError)] = [
            ("attributes", { leaf in
                var result: CFArray?
                let attributes = [kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXPositionAttribute, kAXSizeAttribute]
                return AXUIElementCopyMultipleAttributeValues(leaf.raw, attributes as CFArray, [], &result)
            }), ("value", { one($0, kAXValueAttribute) }), ("children", { one($0, kAXChildrenAttribute) }),
        ]
        for (name, call) in calls {
            var times = Timings(), answered = 0
            for leaf in leaves {
                let start = ContinuousClock.now
                if call(leaf) != .cannotComplete { answered += 1 }
                times.add(start.millisecondsToNow)
            }
            print(String(format: "One %@ call: %.0f ms typical, %.0f ms worst, %d of 5 answered", name, times.typical, times.worst, answered))
        }
        return first
    }

    static func measure(_ window: AXElement, focus: AXElement? = nil, of pid: pid_t, stopAfter: Duration? = nil) async -> Measure {
        let memory = FrameTimes.residentMegabytes(), cpu = WatchBench.cpu(of: pid) ?? 0
        let lateness = Task { () -> Double in
            var worst = 0.0
            while !Task.isCancelled {
                let start = ContinuousClock.now
                try? await Task.sleep(for: .milliseconds(5))
                worst = max(worst, start.millisecondsToNow - 5)
            }
            return worst
        }
        let start = ContinuousClock.now
        let reading = Task.detached { Reading.window(window, focus: focus) }
        let stopper = stopAfter.map { time in
            Task {
                try? await Task.sleep(for: time)
                reading.cancel()
            }
        }
        let tree = await reading.value.tree
        var measure = Measure(elements: tree.nodes.count, depth: depth(of: tree), isWhole: tree.isWhole, hasPage: tree.hasPage, seconds: start.millisecondsToNow / 1_000)
        stopper?.cancel()
        lateness.cancel()
        (measure.growth, measure.appCPU, measure.late) = (FrameTimes.residentMegabytes() - memory, (WatchBench.cpu(of: pid) ?? cpu) - cpu, await lateness.value)
        let then = ContinuousClock.now
        _ = tree.snapshot(app: "", window: "", area: tree.nodes.first?.frame ?? .infinite)
        if !tree.nodes.isEmpty { _ = tree.text(of: 0) }
        measure.after = then.millisecondsToNow / 1_000
        return measure
    }

    static func depth(of tree: ScreenTree) -> Int {
        var depths: [Int] = []
        depths.reserveCapacity(tree.nodes.count)
        for node in tree.nodes { depths.append(node.parent.map { depths[$0] + 1 } ?? 1) }
        return depths.max() ?? 0
    }

    static func area(_ window: AXElement) -> CGFloat { window.frame.map { $0.width * $0.height } ?? 0 }

    static func show(_ name: String, _ measures: [Measure]) {
        let times = Timings(measures.map(\.seconds)), counts = measures.map(\.elements), typical = measures.sorted { $0.seconds < $1.seconds }[measures.count / 2]
        let whole = measures.filter(\.isWhole).count, page = measures.contains(where: \.hasPage) ? ", a web page" : ""
        print(
            String(
                format: "%@: %d to %d elements, depth %d%@, %d of %d whole. Read %.2f s typical, %.2f s slowest, %.0f µs an element. Memory +%.1f MB at most. "
                    + "The app's CPU %.2f s typical. Her main thread late %.0f ms at most. Then snapshot and text %.2f s at most",
                name, counts.min() ?? 0, counts.max() ?? 0, measures.map(\.depth).max() ?? 0, page, whole, measures.count, times.typical, times.worst,
                typical.seconds * 1e6 / Double(max(typical.elements, 1)), measures.map(\.growth).max() ?? 0, Timings(measures.map(\.appCPU)).typical,
                measures.map(\.late).max() ?? 0, measures.map(\.after).max() ?? 0))
    }
}
