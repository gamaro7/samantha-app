import AppKit

@MainActor
final class Heavy: NSObject, NSApplicationDelegate {
    private final class Node: NSAccessibilityElement {
        nonisolated(unsafe) static var delay: ClosedRange<Double>?
        var kids: () -> [Node] = { [] }
        private var stalls: [String: ContinuousClock.Instant] = [:]

        convenience init(_ role: NSAccessibility.Role, _ value: String? = nil, in parent: Any) {
            self.init()
            setAccessibilityRole(role)
            setAccessibilityValue(value)
            setAccessibilityParent(parent)
        }

        private func stall(_ call: String) {
            guard let delay = Self.delay, stalls[call].map({ .now - $0 > .seconds(1) }) ?? true else { return }
            Thread.sleep(forTimeInterval: .random(in: delay))
            stalls[call] = .now
        }

        override func accessibilityRole() -> NSAccessibility.Role? { stall("role"); return super.accessibilityRole() }
        override func accessibilityValue() -> Any? { stall("value"); return super.accessibilityValue() }
        override func accessibilityChildren() -> [Any]? { stall("children"); return kids() }
        override func accessibilityFrame() -> NSRect { NSRect(x: 0, y: 0, width: 20, height: 20) }
    }

    private final class Root: NSView {
        var top: [Any] = []
        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .group }
        override func accessibilityChildren() -> [Any]? { top }
    }

    private let log: FixtureLog, shape: String, count: Int
    private var window: NSWindow!
    private var activity: NSObjectProtocol?

    init(log: FixtureLog, shape: String, count: Int, delay: ClosedRange<Double>?) {
        (self.log, self.shape, self.count) = (log, shape, count)
        Node.delay = delay
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Answering a heavy read")
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        (window.title, window.isReleasedWhenClosed) = ("Heavy", false)
        let root = Root(frame: window.contentLayoutRect)
        window.contentView = root
        root.top = [tree(in: root)]
        window.orderBack(nil)
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(told), name: .init("samantha.fixture"), object: nil, suspensionBehavior: .deliverImmediately)
        log.note("ready")
    }

    private func tree(in root: Any) -> Node {
        let top = Node(.group, in: root)
        switch shape {
        case "deep":
            var last = top
            for _ in 1..<count {
                let next = Node(.group, in: last)
                last.kids = { [next] in [next] }
                last = next
            }
            last.kids = { [unowned top] in [top] }
        case "endless":
            top.kids = Self.endless(below: top)
        case "changing":
            var groups: [Node] = []
            top.kids = { [unowned top] in
                groups = (0..<Int.random(in: 20...40)).map { _ in
                    let group = Node(.group, in: top)
                    var leaves: [Node] = []
                    group.kids = { [unowned group] in
                        leaves = (0..<Int.random(in: 0...50)).map { Node(.staticText, "Step \($0)", in: group) }
                        return leaves
                    }
                    return group
                }
                return groups
            }
        default:
            let groups = stride(from: 0, to: count, by: 1_000).map { first in
                let group = Node(.group, in: top)
                let leaves = (first..<min(first + 1_000, count)).map { Node(.staticText, "Step \($0 + 1)", in: group) }
                group.kids = { leaves }
                return group
            }
            top.kids = { groups }
        }
        return top
    }

    private static func endless(below parent: Node) -> () -> [Node] {
        var child: Node?
        return { [unowned parent] in
            let next = child ?? Node(.group, in: parent)
            if child == nil { (child, next.kids) = (next, endless(below: next)) }
            return [next]
        }
    }

    @objc private func told(_ order: Notification) {
        guard let order = order.object as? String, order.hasPrefix("freeze "), let seconds = Double(order.dropFirst("freeze ".count)) else { return }
        log.note("told \(order)")
        Thread.sleep(forTimeInterval: seconds)
        log.note("thawed")
    }
}
