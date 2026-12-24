import AppKit
import SamanthaRemote
import WebKit

@MainActor
final class Helper: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKScriptMessageHandlerWithReply, WKNavigationDelegate {
    private var relay = Relay()
    private var waiting: [(String, [String: Any])]? = []
    private let view: WKWebView
    private let door = DoorServer()
    private let window = NSWindow(contentRect: .init(x: -20_000, y: -20_000, width: 10, height: 10), styleMask: .borderless, backing: .buffered, defer: false)
    private let encoder = JSONEncoder(), decoder = JSONDecoder()

    override init() {
        let setup = WKWebViewConfiguration()
        setup.preferences.inactiveSchedulingPolicy = .none
        setup.websiteDataStore = .nonPersistent()
        view = WKWebView(frame: .init(x: 0, y: 0, width: 10, height: 10), configuration: setup)
        super.init()
        setup.userContentController.add(self, name: "out")
        setup.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "door")
        view.navigationDelegate = self
        window.contentView = view
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderFrontRegardless()
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let text = message.body as? String, let event = try? decoder.decode(HelperWire.Event.self, from: Data(text.utf8)) else { return }
        switch relay.check(event) {
        case .pass: write(event)
        case .drop: break
        case .close: if let link = relay.link(event) { call("Mac.close(link)", ["link": link]) }
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) { await door.handle(message.body) }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let held = waiting ?? []
        waiting = nil
        for (body, arguments) in held { call(body, arguments) }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        write(.init(quit: true))
        return .terminateLater
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { exit(1) }

    func command(_ line: String) {
        guard let command = try? decoder.decode(HelperWire.Command.self, from: Data(line.utf8)) else { return }
        if let script = command.load {
            waiting = waiting ?? []
            view.loadHTMLString("<!DOCTYPE html><meta charset=utf-8><script>\(script)</script>", baseURL: URL(string: "https://localhost/"))
        }
        if let rooms = command.listen, let list = try? encoder.encode(rooms) { call("Mac.listen(JSON.parse(list))", ["list": String(decoding: list, as: UTF8.self)]) }
        if let send = command.send {
            if let text = send.text { call("Mac.send(link, text)", ["link": send.link, "text": text]) }
            if let kind = send.kind, let data = send.data { call("Mac.sendBytes(link, kind, data)", ["link": send.link, "kind": Int(kind), "data": data]) }
        }
        if let link = command.trust { relay.trust(link) }
        if let link = command.close { call("Mac.close(link)", ["link": link]) }
        if command.status == true { call("Mac.status()", [:]) }
        if let hearing = command.hear { call("Mac.hear(link, on)", ["link": hearing.link, "on": hearing.on]) }
    }

    func closeOverdue() {
        for link in relay.overdue() { call("Mac.close(link)", ["link": link]) }
        door.closeWhatIsOver()
    }

    func write(_ event: HelperWire.Event) {
        guard let line = HelperWire.line(event) else { return }
        try? FileHandle.standardOutput.write(contentsOf: line)
    }

    private func call(_ body: String, _ arguments: [String: Any]) {
        guard waiting == nil else { return waiting?.append((body, arguments)) ?? () }
        view.callAsyncJavaScript(body, arguments: arguments, in: nil, in: .page) { _ in }
    }
}

signal(SIGPIPE, SIG_IGN)
NSApplication.shared.setActivationPolicy(.prohibited)
let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Remote")
let helper = Helper()
NSApplication.shared.delegate = helper
Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { helper.closeOverdue() } }
Thread.detachNewThread {
    while let line = readLine(strippingNewline: true) { DispatchQueue.main.async { MainActor.assumeIsolated { helper.command(line) } } }
    exit(0)
}
helper.write(.init(ready: true))
NSApplication.shared.run()
withExtendedLifetime(activity) {}
