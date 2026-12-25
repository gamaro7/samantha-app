import ApplicationServices
import Foundation
import SamanthaControl
import SamanthaCore

@MainActor
enum StepReadBench {
    private enum Kind: String, CaseIterable {
        case press = "press by number", click = "click at a point", type = "type into a box", key = "key", menu = "menu", scroll = "scroll", send = "write and send"

        var request: String {
            switch self {
            case .press, .click: "Say hello"
            case .type: "Type a line into Name"
            case .key: "Press right"
            case .menu: "Zoom in"
            case .scroll: "Scroll down"
            case .send: "Send it in FixtureApp"
            }
        }
    }

    private struct Reads {
        let whole: [Double], walks: Int

        init(_ news: [String]) {
            whole = news.filter { $0.hasSuffix(" read whole") }.compactMap { $0.split(separator: " ").first.flatMap { Double($0) } }
            walks = news.count { $0.hasSuffix(" walked whole") } - whole.count
        }
    }

    private struct Part { let time: Double, reads: Reads }

    private struct Step {
        let doing: Part, settling: Part, picturing: Part, looking: Part
        var parts: [Part] { [doing, settling, picturing, looking] }
        var time: Double { parts.map(\.time).reduce(0, +) }
        var reads: Int { parts.map(\.reads.whole.count).reduce(0, +) }
        var walks: Int { parts.map(\.reads.walks).reduce(0, +) }
        var sinceSettled: Double? { settling.reads.whole.last.flatMap { settled in looking.reads.whole.last.map { ($0 - settled) * 1_000 } } }
    }

    private struct Window {
        let name: String, crowd: Int
        var elements = 0, reads = Timings(), walks = Timings(), steps: [Kind: [Step]] = [:]
    }

    private static let lastStart = Duration.seconds(50), limit = Duration.seconds(58)

    static func run(_ options: Options, _ runs: Int) async throws {
        try EndToEnd.needScreenRecording()
        try EndToEnd.needSamanthaQuit()
        let start = ContinuousClock.now, fixture = try await EndToEnd.Fixture(), computer = Computer(isAssistant: { _ in false })
        defer { fixture.end() }
        let stopper = Task {
            try await Task.sleep(until: start + limit)
            print("FAILED: stopped after \(limit)")
            fixture.end()
            exit(1)
        }
        defer { stopper.cancel() }
        var windows = [Window(name: "Small", crowd: 2), Window(name: "Normal", crowd: 1_000), Window(name: "Very large", crowd: options.int("count", 4_000))]
        for kinds in [Kind.allCases.filter { $0 != .send }, [.send]] {
            if kinds == [.send] { await fixture.tell("chat") }
            for run in 1...runs {
                for index in windows.indices where .now - start < lastStart {
                    try await gauge(&windows[index], fixture)
                    _ = try await computer.photograph(longEdge: ScreenMap.longEdge)
                    var seen = try await computer.look()
                    for kind in kinds where .now - start < lastStart {
                        let step = try await step(kind, run, &seen, computer, fixture)
                        windows[index].steps[kind, default: []].append(step)
                    }
                }
            }
        }
        for window in windows { show(window, of: runs) }
        print(String(format: "Took %.0f s", start.millisecondsToNow / 1_000))
    }

    private static func gauge(_ window: inout Window, _ fixture: EndToEnd.Fixture) async throws {
        try await fixture.front()
        guard await fixture.tell("crowd \(window.crowd)") else { throw BenchError("The dummy app didn't fill its window") }
        let pid = fixture.app.processIdentifier, app = AXElement.app(pid)
        guard let shown = app.element(kAXFocusedWindowAttribute) else { throw BenchError("The dummy app shows no window") }
        let measure = await ReadBench.measure(shown, focus: app.element(kAXFocusedUIElementAttribute), of: pid), read = Reads(fixture.news())
        let start = ContinuousClock.now
        _ = await Task.detached { shown.outsidePages.count }.value
        let time = start.millisecondsToNow, walked = Reads(fixture.news())
        guard read.whole.count == 1, read.walks == 0, walked.whole.isEmpty, walked.walks == 1 else {
            throw BenchError("The dummy app counted \(read.whole.count) full reads and \(read.walks) walks for one read, \(walked.whole.count) and \(walked.walks) for one walk")
        }
        window.elements = measure.elements
        window.reads.add(measure.seconds * 1_000)
        window.walks.add(time)
    }

    private static func step(_ kind: Kind, _ run: Int, _ seen: inout Snapshot, _ computer: Computer, _ fixture: EndToEnd.Fixture) async throws -> Step {
        func control(_ label: String) throws -> Snapshot.Control {
            guard let found = seen.controls.first(where: { $0.label == label }) else { throw BenchError("“\(label)” isn't on screen") }
            return found
        }
        func part(_ work: () async throws -> Void) async throws -> Part {
            let start = ContinuousClock.now
            try await work()
            return Part(time: start.millisecondsToNow, reads: Reads(fixture.news()))
        }
        try await fixture.front()
        let action: Action
        switch kind {
        case .press: action = .press(control: try await EndToEnd.given(try control("Say hello"), by: computer))
        case .click:
            guard let at = try control("Say hello").at else { throw BenchError("“Say hello” has no place in the picture") }
            action = .click(x: at.x, y: at.y, .left)
        case .type: action = .type(control: try await EndToEnd.given(try control("Name"), by: computer), text: "line \(run)")
        case .key: action = .key(KeyCombo([], "right"))
        case .menu: action = .menu(["View", "Zoom In"])
        case .scroll: action = .scroll(control: nil, .down, pixels: 300)
        case .send: action = .write(app: "FixtureApp", text: "line \(run)", send: true)
        }
        fixture.forget()
        let doing = try await part {
            let outcome = await computer.perform([action], for: UserRequest(kind.request))
            switch outcome {
            case .done, .landed, .text: break
            default: throw BenchError("\(kind.rawValue): \(EndToEnd.describe(outcome))")
            }
        }
        let settling = try await part { _ = await computer.settle() }
        let picturing = try await part {
            _ = await computer.place()
            _ = try await computer.photograph(longEdge: ScreenMap.longEdge)
        }
        let looking = try await part { seen = try await computer.lookAhead() }
        return Step(doing: doing, settling: settling, picturing: picturing, looking: looking)
    }

    private static func show(_ window: Window, of runs: Int) {
        func range(_ counts: [Int]) -> String {
            let least = counts.min() ?? 0, most = counts.max() ?? 0
            return least == most ? "\(least)" : "\(least) to \(most)"
        }
        print(String(format: "\n%@ window, %d elements. One full read: %.0f ms typical, %.0f ms slowest. One walk for roles and children: %.0f ms typical, %.0f ms slowest",
            window.name, window.elements, window.reads.typical, window.reads.worst, window.walks.typical, window.walks.worst))
        for kind in Kind.allCases {
            let steps = window.steps[kind] ?? []
            guard !steps.isEmpty else {
                print("  \(kind.rawValue): not reached in time")
                continue
            }
            func typical(_ part: KeyPath<Step, Part>) -> Double { Timings(steps.map { $0[keyPath: part].time }).typical }
            func reads(_ part: KeyPath<Step, Part>) -> String { range(steps.map { $0[keyPath: part].reads.whole.count }) }
            let times = Timings(steps.map(\.time)), counts = Timings(steps.map { Double($0.reads) }), twice = steps.filter { $0.sinceSettled != nil }
            print(String(
                format: "  %@, %d of %d runs: %.0f ms typical, %.0f ms slowest (doing %.0f, settling %.0f, picture %.0f, looking %.0f)", kind.rawValue, steps.count, runs,
                times.typical, times.worst, typical(\.doing), typical(\.settling), typical(\.picturing), typical(\.looking)))
            print(String(
                format: "    full reads %@ (doing %@, settling %@, looking %@), walks %@. The reads take %.0f ms typical, %.0f ms slowest, %.0f%% of the step", range(steps.map(\.reads)),
                reads(\.doing), reads(\.settling), reads(\.looking), range(steps.map(\.walks)), counts.typical * window.reads.typical, counts.worst * window.reads.worst,
                Timings(steps.map { Double($0.reads) * window.reads.typical / $0.time * 100 }).typical))
            guard !twice.isEmpty else { continue }
            print(String(
                format: "    read twice in %d of %d: handing on the first saves %.0f ms, %.0f%% of the step, and makes her list %.0f ms older, %.0f ms at most", twice.count,
                steps.count, window.reads.typical, Timings(twice.map { window.reads.typical / $0.time * 100 }).typical, Timings(twice.compactMap(\.sinceSettled)).typical,
                Timings(twice.compactMap(\.sinceSettled)).worst))
        }
    }
}
