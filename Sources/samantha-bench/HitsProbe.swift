import AppKit
import SamanthaControl
import SamanthaCore

enum HitsProbe {
    static func run(_ options: Options) async throws {
        try await EndToEnd.needAccessibility()
        let name = options.string("app", "Finder"), count = max(1, options.int("count", 60))
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name }) else { throw BenchError("\(name) isn't running") }
        await Computer.wake(app.processIdentifier)
        let root = AXElement.app(app.processIdentifier)
        guard let window = root.element(kAXMainWindowAttribute) ?? root.elements(kAXWindowsAttribute).first, let area = window.frame?.insetBy(dx: 10, dy: 10),
            !area.isEmpty
        else { throw BenchError("\(name) has no window") }
        var times: [Double] = [], wrongAtFirst = 0, wrong: [String] = []
        for _ in 0..<count {
            let point = CGPoint(x: .random(in: area.minX...area.maxX), y: .random(in: area.minY...area.maxY))
            let first = root.element(at: point), asked = ContinuousClock.now
            let settled = try await root.exactElement(at: point)
            times.append((ContinuousClock.now - asked) / .milliseconds(1))
            try await Task.sleep(for: .milliseconds(600))
            let truth = root.element(at: point)
            if first != truth { wrongAtFirst += 1 }
            if settled != truth, !isInside(settled, truth) { wrong.append("  \(described(settled)) was \(described(truth))") }
        }
        times.sort()
        wrong.forEach { print($0) }
        report(
            "\(name): what is under \(count) spots", wrong.isEmpty,
            String(
                format: "wrong at the first answer %d, once settled %d; settling took %.0f ms typical, %.0f ms at the 90th percentile, %.0f ms worst", wrongAtFirst,
                wrong.count, times[count / 2], times[count * 9 / 10], times[count - 1]))
    }

    private static func isInside(_ element: AXElement?, _ group: AXElement?) -> Bool {
        guard let element else { return false }
        return sequence(first: element) { $0.element(kAXParentAttribute) }.prefix(40).contains { $0 == group }
    }

    private static func described(_ element: AXElement?) -> String { element.map { "\($0.role) “\($0.label.prefix(30))”" } ?? "nothing" }
}
