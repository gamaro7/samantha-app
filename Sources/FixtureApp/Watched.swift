import AppKit
import SamanthaTesting
import WebKit

@MainActor
final class FixtureLog {
    private let file: FileHandle

    init(path: String) {
        FileManager.default.createFile(atPath: path, contents: nil)
        file = FileHandle(forWritingAtPath: path) ?? .nullDevice
    }

    func note(_ what: String) { file.write(Data((what.replacing("\n", with: "\\n") + "\n").utf8)) }

    func mark(_ what: String) { note(String(format: "%.3f ", Date().timeIntervalSince1970) + what) }
}

@MainActor
final class Watched: NSObject, NSApplicationDelegate, NSWindowDelegate, WKScriptMessageHandler {
    private let log: FixtureLog
    private let trace: WatchTrace?
    private let place: String
    private let page: URL?
    private let isAwake: Bool
    private var window: NSWindow!
    private var activity: NSObjectProtocol?
    private var cover: NSWindow?
    private var titles: NSKeyValueObservation?
    private let texts = NSStackView(), buttons = NSStackView(), busy = NSProgressIndicator()

    init(log: FixtureLog, plan: URL, place: String, page: URL?, isAwake: Bool) {
        self.log = log
        trace = try? JSONDecoder().decode(WatchTrace.self, from: Data(contentsOf: plan))
        (self.place, self.page, self.isAwake) = (place, page, isAwake)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 560), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        (window.title, window.delegate, window.isReleasedWhenClosed) = ("Bot", self, false)
        if isAwake { activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Playing a watched plan") }
        if let page {
            let setup = WKWebViewConfiguration()
            if isAwake { setup.preferences.inactiveSchedulingPolicy = .none }
            setup.userContentController.add(self, name: "note")
            let web = WKWebView(frame: window.contentLayoutRect, configuration: setup)
            titles = web.observe(\.title) { [weak self] web, _ in MainActor.assumeIsolated { self?.window.title = web.title ?? "" } }
            web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
            window.contentView = web
        } else {
            let column = NSStackView(views: [texts, buttons])
            for stack in [column, texts] { (stack.orientation, stack.alignment) = (.vertical, .leading) }
            column.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
            (busy.style, busy.isIndeterminate) = (.bar, true)
            window.contentView = column
        }
        window.center()
        window.orderBack(nil)
        switch place {
        case "covered":
            let cover = NSWindow(contentRect: window.frame, styleMask: [.titled], backing: .buffered, defer: false)
            (cover.title, cover.isReleasedWhenClosed) = ("Cover", false)
            cover.order(.above, relativeTo: window.windowNumber)
            self.cover = cover
        case "minimised": window.miniaturize(nil)
        case "hidden": NSApp.hide(nil)
        default: break
        }
        log.mark("ready \(place)\(isAwake ? ", awake" : "")")
        if page == nil { play() }
    }

    private func play() {
        guard let frames = trace?.frames else { return log.mark("no plan") }
        let start = Date()
        Task {
            for (index, frame) in frames.enumerated() {
                let wait = start.addingTimeInterval(frame.at).timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                log.mark("frame \(index)")
                switch frame.state {
                case .shown(let screen): show(screen)
                case .busy: freeze(until: start.addingTimeInterval(frames.indices.contains(index + 1) ? frames[index + 1].at : frame.at))
                case .closed: window.close()
                case .quit: NSApp.terminate(nil)
                }
            }
        }
    }

    private func freeze(until end: Date) { Thread.sleep(until: end) }

    private func show(_ screen: WatchScreen) {
        window.title = screen.title
        for (index, text) in screen.texts.enumerated() {
            if let label = texts.arrangedSubviews.dropFirst(index).first as? NSTextField {
                if label.stringValue != text { label.stringValue = text }
            } else {
                texts.addArrangedSubview(NSTextField(wrappingLabelWithString: text))
            }
        }
        for (index, title) in screen.buttons.enumerated() {
            if let button = buttons.arrangedSubviews.dropFirst(index).first as? NSButton {
                if button.title != title { button.title = title }
            } else {
                buttons.addArrangedSubview(NSButton(title: title, target: nil, action: nil))
            }
        }
        for (stack, count) in [(texts, screen.texts.count), (buttons, screen.buttons.count)] {
            while stack.arrangedSubviews.count > count { stack.arrangedSubviews.last?.removeFromSuperview() }
        }
        if screen.isBusy, busy.superview == nil {
            (window.contentView as? NSStackView)?.addArrangedSubview(busy)
            busy.startAnimation(nil)
        } else if !screen.isBusy, busy.superview != nil {
            busy.removeFromSuperview()
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let body = "\(message.body)"
        switch body {
        case "close": window.close()
        case "quit": NSApp.terminate(nil)
        default: log.note(body)
        }
    }

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        log.mark("visible \(window.occlusionState.contains(.visible))")
    }

    func windowWillClose(_ notification: Notification) { if notification.object as? NSWindow === window { log.mark("closed") } }
    func applicationWillTerminate(_ notification: Notification) { log.mark("quit") }
}
