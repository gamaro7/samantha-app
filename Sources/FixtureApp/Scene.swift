import AppKit

@MainActor
final class Scene: NSObject, NSApplicationDelegate {
    private let board = Tunes(), log: FixtureLog
    private var window: NSWindow!

    init(log: FixtureLog) { self.log = log }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = board.window(title: "Tunes")
        board.note = { [weak self] in self?.note($0) }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(told), name: .init("samantha.fixture"), object: nil, suspensionBehavior: .deliverImmediately)
        log.note("ready")
    }

    private func note(_ what: String) { log.note("music \(what)") }

    @objc private func told(_ order: Notification) {
        let order = order.object as? String ?? ""
        if order == "clear" {
            board.reset()
        } else if order.hasPrefix("playing ") {
            board.start(String(order.dropFirst("playing ".count)))
        } else if order.hasPrefix("slow "), let milliseconds = Int(order.dropFirst("slow ".count)) {
            board.delay = .milliseconds(milliseconds)
        } else {
            return
        }
        log.note("told \(order)")
    }
}
