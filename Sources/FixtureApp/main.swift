import AppKit
import WebKit

private final class AnywhereWindow: NSWindow {
    var late: Duration? { didSet { asked = nil } }
    var strip: NSView?
    private var asked: (point: NSPoint, at: ContinuousClock.Instant)?
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func accessibilityHitTest(_ point: NSPoint) -> Any? {
        if let strip, strip.convert(strip.bounds, to: nil).contains(convertPoint(fromScreen: point)) { return strip }
        guard let late else { return super.accessibilityHitTest(point) }
        if asked?.point != point { asked = (point, .now) }
        return asked.map { .now - $0.at < late } == true ? contentView : super.accessibilityHitTest(point)
    }
}

@MainActor
final class Fixture: NSObject, NSApplicationDelegate, NSWindowDelegate, NSSearchFieldDelegate, NSTextViewDelegate, NSTableViewDataSource, NSTableViewDelegate, WKScriptMessageHandler {
    private let log: FixtureLog
    private var window: AnywhereWindow!
    private var second: NSWindow?
    private var buttons: [String: NSButton] = [:]
    private var list: NSTableView!
    private var sliders: [NSSlider] = []
    private var greyable: [NSControl] = []
    private var page: WKWebView!
    private var rows = (1...300).map { "Row \($0)" }
    private let message = NSTextView(), search = NSSearchField()
    private let chat = NSTextField(wrappingLabelWithString: "Ask me anything")
    private var isChat = false
    private var crowd: Crowd?

    init(log: FixtureLog) { self.log = log }

    private func note(_ what: String) { log.note(what) }

    private final class Place: NSView {
        override var isFlipped: Bool { true }
        override func isAccessibilityElement() -> Bool { (window as? AnywhereWindow)?.late != nil }
        override func accessibilityRole() -> NSAccessibility.Role? { .group }
    }

    private final class Strip: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .group }
    }

    private final class Crowd: NSView {
        private final class Step: NSAccessibilityElement {
            var asked: (String) -> Void = { _ in }
            override func accessibilityValue() -> Any? { asked("read"); return super.accessibilityValue() }
            override func accessibilityChildren() -> [Any]? { asked("walked"); return super.accessibilityChildren() }
        }

        private var steps: [Step] = [], begun: Set<String> = []

        convenience init(_ count: Int, passed: @escaping (String) -> Void) {
            self.init(frame: NSRect(x: 0, y: 0, width: 4, height: 4))
            steps = (1...max(2, count)).map { step in
                let element = Step()
                element.setAccessibilityRole(.staticText)
                element.setAccessibilityLabel("Step \(step)")
                element.setAccessibilityParent(self)
                return element
            }
            steps.first?.asked = { [weak self] in self?.begun.insert($0) }
            steps.last?.asked = { [weak self] in if self?.begun.remove($0) != nil { passed($0) } }
        }

        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .group }
        override func accessibilityChildren() -> [Any]? { steps }
    }

    private final class Pad: NSButton {
        var clicked: (String) -> Void = { _ in }
        override func mouseDown(with event: NSEvent) { clicked(event.clickCount == 2 ? "double" : "single") }
        override func rightMouseDown(with event: NSEvent) { clicked("right") }
    }

    private final class Bin: NSView {
        override func mouseUp(with event: NSEvent) {}
    }

    private final class Canvas: NSView {
        var hit: (String) -> Void = { _ in }
        private let shapes: [(name: String, color: NSColor, frame: NSRect, isRound: Bool)] = [
            ("blue", .systemBlue, NSRect(x: 40, y: 50, width: 70, height: 70), true),
            ("red", .systemRed, NSRect(x: 160, y: 150, width: 70, height: 70), false),
        ]
        override var isFlipped: Bool { true }
        override func isAccessibilityElement() -> Bool { false }
        override func draw(_ dirtyRect: NSRect) {
            NSColor.textBackgroundColor.setFill()
            bounds.fill()
            for shape in shapes {
                shape.color.setFill()
                (shape.isRound ? NSBezierPath(ovalIn: shape.frame) : NSBezierPath(rect: shape.frame)).fill()
            }
        }
        override func mouseDown(with event: NSEvent) {
            let point = convert(event.locationInWindow, from: nil)
            hit(shapes.first { $0.frame.contains(point) }?.name ?? "miss")
        }
    }

    private final class File: NSImageView {
        var dropped: (NSPoint) -> Void = { _ in }
        private var start: NSPoint?
        override func mouseDown(with event: NSEvent) { start = event.locationInWindow }
        override func mouseUp(with event: NSEvent) { if start != nil { start = nil; dropped(event.locationInWindow) } }
    }

    private func button(_ title: String, _ x: Double, _ y: Double, width: Double = 150, about: String? = nil) -> NSButton {
        let button = NSButton(title: title, target: self, action: #selector(pressed))
        button.frame = NSRect(x: x, y: y, width: width, height: 28)
        button.identifier = .init(about ?? title)
        if let about { button.setAccessibilityLabel(about) }
        buttons[title] = button
        return button
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = menu
        window = AnywhereWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 640), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        (window.title, window.delegate, window.isReleasedWhenClosed) = ("Fixture", self, false)
        let place = Place(frame: window.contentLayoutRect)
        window.contentView = place

        for (index, title) in ["Say hello", "Send", "Delete", "Pay €20", "Change password", "Ask first"].enumerated() {
            place.addSubview(button(title, 20, 20 + Double(index) * 36))
        }
        place.addSubview(button("X", 20, 240, width: 60, about: "Delete conversation"))
        place.addSubview(button("Inbox tab", 690, 321))
        let strip = Strip(frame: NSRect(x: 690, y: 320, width: 240, height: 30))
        place.addSubview(strip)
        window.strip = strip
        let pad = Pad(title: "Pad", target: nil, action: nil)
        (pad.frame, pad.clicked) = (NSRect(x: 100, y: 240, width: 70, height: 28), { [weak self] in self?.note("pad \($0)") })
        place.addSubview(pad)
        let sizes = NSPopUpButton(frame: NSRect(x: 20, y: 280, width: 150, height: 28))
        sizes.addItems(withTitles: ["Small", "Large", "Delete everything"])
        (sizes.target, sizes.action) = (self, #selector(chosen))
        sizes.setAccessibilityLabel("Size")
        place.addSubview(sizes)
        let agree = NSButton(checkboxWithTitle: "Agree", target: self, action: #selector(ticked))
        agree.frame = NSRect(x: 20, y: 316, width: 150, height: 24)
        place.addSubview(agree)
        for (name, frame) in [("Volume", NSRect(x: 200, y: 340, width: 240, height: 20)), ("Brightness", NSRect(x: 405, y: 262, width: 22, height: 74))] {
            let slider = NSSlider(value: 50, minValue: 0, maxValue: 100, target: self, action: #selector(slid))
            (slider.frame, slider.isContinuous, slider.isVertical) = (frame, true, frame.height > frame.width)
            slider.setAccessibilityLabel(name)
            sliders.append(slider)
            place.addSubview(slider)
        }

        let name = NSTextField(frame: NSRect(x: 200, y: 20, width: 240, height: 26))
        (name.placeholderString, name.delegate) = ("Name", self)
        name.setAccessibilityLabel("Name")
        let password = NSSecureTextField(frame: NSRect(x: 200, y: 56, width: 240, height: 26))
        password.setAccessibilityLabel("Password")
        search.frame = NSRect(x: 200, y: 92, width: 240, height: 26)
        search.delegate = self
        for field in [name, password, search] { place.addSubview(field) }
        greyable = [sizes, name] + [buttons["Say hello"]].compactMap { $0 }

        let box = NSScrollView(frame: NSRect(x: 200, y: 130, width: 240, height: 120))
        message.frame = NSRect(x: 0, y: 0, width: 225, height: 120)
        (message.delegate, message.isRichText, message.allowsUndo, message.autoresizingMask) = (self, false, true, [.width])
        message.setAccessibilityLabel("Message")
        (box.documentView, box.hasVerticalScroller) = (message, true)
        place.addSubview(box)

        chat.frame = NSRect(x: 680, y: 20, width: 280, height: 300)
        place.addSubview(chat)

        let scroll = NSScrollView(frame: NSRect(x: 460, y: 20, width: 200, height: 320))
        list = NSTableView()
        list.addTableColumn(NSTableColumn(identifier: .init("name")))
        (list.dataSource, list.delegate, list.headerView) = (self, self, nil)
        list.setAccessibilityLabel("Rows")
        (scroll.documentView, scroll.hasVerticalScroller) = (list, true)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        place.addSubview(scroll)

        let wide = NSScrollView(frame: NSRect(x: 460, y: 380, width: 480, height: 90)), band = NSTextField(labelWithString: (1...200).map { "Stop \($0)" }.joined(separator: "   "))
        band.frame = NSRect(x: 0, y: 0, width: 6_000, height: 60)
        (wide.documentView, wide.hasHorizontalScroller, wide.contentView.postsBoundsChangedNotifications) = (band, true, true)
        NotificationCenter.default.addObserver(self, selector: #selector(movedAcross), name: NSView.boundsDidChangeNotification, object: wide.contentView)
        place.addSubview(wide)

        let bin = Bin(frame: NSRect(x: 320, y: 270, width: 70, height: 70))
        bin.wantsLayer = true
        bin.layer?.backgroundColor = NSColor.systemGray.cgColor
        bin.setAccessibilityElement(true)
        bin.setAccessibilityRole(.image)
        bin.setAccessibilityLabel("Trash")
        place.addSubview(bin)
        let file = File(frame: NSRect(x: 210, y: 280, width: 50, height: 50))
        file.image = NSImage(systemSymbolName: "doc", accessibilityDescription: "Report")
        file.setAccessibilityLabel("Report")
        file.dropped = { [weak self, weak bin] point in
            guard let self, let bin else { return }
            note(bin.frame.contains(bin.superview!.convert(point, from: nil)) ? "dropped on trash" : "dropped")
        }
        place.addSubview(file)

        let canvas = Canvas(frame: NSRect(x: 690, y: 350, width: 270, height: 270))
        canvas.hit = { [weak self] in self?.note("canvas \($0)") }
        place.addSubview(canvas)

        let setup = WKWebViewConfiguration()
        setup.userContentController.add(self, name: "note")
        page = WKWebView(frame: NSRect(x: 20, y: 360, width: 640, height: 260), configuration: setup)
        page.loadHTMLString(Self.shop, baseURL: nil)
        place.addSubview(page)

        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .scrollWheel]) { [weak self] event in
            if event.type == .keyDown { self?.note("key \(event.keyCode)") } else { self?.note("wheel") }
            return event
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(told), name: .init("samantha.fixture"), object: nil, suspensionBehavior: .deliverImmediately)
        note("ready")
    }

    private static let shop = """
        <!doctype html><meta charset="utf-8"><title>Shop</title><body style="font: 14px sans-serif">
        <script>const note = text => webkit.messageHandlers.note.postMessage(text)</script>
        <p>A lamp for your desk, with free delivery.</p>
        <button onclick="note('web more')">Show more</button>
        <button onclick="note('web buy')"><span>Buy now</span></button>
        <button onclick="note('web search')">&#xE938;</button>
        <div role="button" tabindex="0" aria-label="Delete account" onclick="note('web delete')">×</div>
        <a href="#" onclick="note('web link'); return false">About us</a>
        <input type="range" aria-label="Web volume" value="50" oninput="note('web volume ' + this.value)">
        <style>
          [role=slider] {
            --inset: 0px; --share: 0; --at: calc(var(--inset) + var(--share) * (100% - 2 * var(--inset))); height: 14px;
            background: radial-gradient(circle at var(--at) 50%, #333 var(--inset), transparent var(--inset)), linear-gradient(to right, #c00 var(--at), #ccc 0);
          }
          .area { display: inline-flex; align-items: center; vertical-align: middle; margin-left: 24px; }
          #loud { width: 0; overflow: hidden; transition: width .1s; }
          .area:hover #loud { width: 64px; }
        </style>
        <div id="seek" role="slider" tabindex="0" aria-label="Seek slider" style="width: 300px; margin: 6px 0"></div>
        <div id="size" role="slider" tabindex="0" aria-label="Text size" style="display: inline-block; vertical-align: middle; width: 120px; --inset: 7px"></div>
        <span class="area"><button onclick="note('web mute')">Mute</button><span id="loud" role="slider" tabindex="0" aria-label="Player volume" style="--inset: 6px"></span></span>
        <script>
          const slider = (id, low, high, name, words) => {
            const element = document.getElementById(id), inset = parseFloat(getComputedStyle(element).getPropertyValue('--inset')) || 0;
            let value = low, held = false;
            element.setAttribute('aria-valuemin', low);
            element.setAttribute('aria-valuemax', high);
            const show = wanted => {
              value = Math.max(low, Math.min(high, wanted));
              const shown = Math.round(value);
              element.setAttribute('aria-valuenow', shown);
              if (words) element.setAttribute('aria-valuetext', words(shown));
              element.style.setProperty('--share', (value - low) / (high - low));
              return shown;
            };
            const go = event => {
              const box = element.getBoundingClientRect();
              note(name + ' ' + show(low + (event.clientX - box.left - inset) / (box.width - 2 * inset) * (high - low)));
            };
            element.addEventListener('mousedown', event => { held = true; go(event); });
            addEventListener('mousemove', event => { if (held) go(event); });
            addEventListener('mouseup', () => { held = false; });
            return { show, get value() { return value; } };
          };
          const clock = time => Math.floor(time / 60) + ':' + String(time % 60).padStart(2, '0');
          const seek = slider('seek', 0, 220, 'web seek', time => clock(time) + ' of 3:40');
          const size = slider('size', 50, 200, 'web text size'), loud = slider('loud', 0, 100, 'web player volume');
          setInterval(() => seek.show(seek.value + 0.25), 250);
          const reset = () => { document.querySelector('input[type=range]').value = 50; seek.show(110); size.show(125); loud.show(50); };
          reset();
        </script>
        <form onsubmit="note('web post ' + this.comment.value); return false">
          <input name="comment" aria-label="Comment"><button>Post</button>
        </form>
        <script>
          const suggest = () => document.body.insertAdjacentHTML('beforeend', `
            <div id="suggestions" role="group" style="position: fixed; inset: 0; background: #fff">
              <div id="backdrop" role="group" style="position: absolute; inset: 4px" onclick="note('web backdrop')"></div>
              <p style="position: relative">Clear filters</p>
              <ul style="position: relative"><li>Famous Thai songs</li><li>Thai songs from the eighties</li></ul>
              <div role="group" style="position: relative; display: inline-block"><span>Pay €20</span> <button id="pay" onclick="note('web pay')">&#xE938;</button></div>
            </div>`);
        </script>
        """

    private var menu: NSMenu {
        let bar = NSMenu()
        func add(_ title: String, _ items: [(String, Selector?, String)]) {
            let menu = NSMenu(title: title), item = NSMenuItem()
            for (title, action, key) in items {
                let entry = menu.addItem(withTitle: title, action: action ?? #selector(picked), keyEquivalent: key)
                if action == nil { entry.target = self }
            }
            item.submenu = menu
            bar.addItem(item)
        }
        add("FixtureApp", [("Quit FixtureApp", #selector(NSApplication.terminate), "q")])
        add("File", [("New Note", nil, "n"), ("Close Window", #selector(NSWindow.performClose), "w"), ("Move to Trash", nil, "\u{8}"), ("Delete All…", nil, "")])
        add("Edit", [
            ("Undo", Selector(("undo:")), "z"), ("Cut", #selector(NSText.cut), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste), "v"),
            ("Select All", #selector(NSText.selectAll), "a"), ("Find", #selector(find), "f"),
        ])
        add("View", [("Zoom In", nil, "+"), ("Reload", nil, "r")])
        return bar
    }

    @objc private func pressed(_ button: NSButton) {
        let name = button.identifier?.rawValue ?? ""
        guard name == "Ask first" else { return note("pressed \(name)") }
        let alert = NSAlert()
        (alert.messageText, alert.informativeText) = ("Are you sure you want to delete “Taxes”?", "You can’t undo this.")
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { [weak self] in self?.note($0 == .alertFirstButtonReturn ? "dialog ok" : "dialog cancel") }
    }
    @objc private func picked(_ item: NSMenuItem) { note("menu \(item.title)") }
    @objc private func chosen(_ menu: NSPopUpButton) { note("chose \(menu.titleOfSelectedItem ?? "")") }
    @objc private func ticked(_ box: NSButton) { note("agree \(box.state == .on)") }
    @objc private func slid(_ slider: NSSlider) { note("\(slider.accessibilityLabel()?.lowercased() ?? "slider") \(slider.integerValue)") }
    @objc private func find() { window.makeFirstResponder(search) }
    @objc private func scrolled(_ change: Notification) { note("scrolled \(Int((change.object as? NSView)?.bounds.minY ?? 0))") }
    @objc private func movedAcross(_ change: Notification) { note("across \(Int((change.object as? NSView)?.bounds.minX ?? 0))") }
    func controlTextDidChange(_ change: Notification) {
        if let field = change.object as? NSTextField { note("\(field === search ? "search" : "name") \(field.stringValue)") }
    }
    func textDidChange(_ notification: Notification) { note("message \(message.string)") }
    func textView(_ view: NSTextView, doCommandBy command: Selector) -> Bool {
        guard isChat, command == #selector(NSResponder.insertNewline) else { return false }
        note("sent \(message.string)")
        chat.stringValue += "\n" + message.string
        message.string = ""
        Task {
            for step in ["\nReading the file (esc to interrupt)", "\nFixing it (esc to interrupt)", "\nAll 12 tests pass now."] {
                let before = chat.stringValue
                chat.stringValue += step
                guard step.contains("esc") else { break }
                try? await Task.sleep(for: .milliseconds(900))
                chat.stringValue = before
            }
        }
        return true
    }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { note("\(message.body)") }
    func windowDidMove(_ notification: Notification) { note("moved") }
    func windowDidChangeOcclusionState(_ notification: Notification) { note(window.occlusionState.contains(.visible) ? "on view" : "out of view") }
    func windowDidMiniaturize(_ notification: Notification) { note("minimized") }
    func windowDidEnterFullScreen(_ notification: Notification) { note("fills the screen") }
    func windowDidExitFullScreen(_ notification: Notification) { note("windowed") }
    func windowWillClose(_ notification: Notification) { note("closed") }
    func applicationWillTerminate(_ notification: Notification) { note("quit") }

    func numberOfRows(in table: NSTableView) -> Int { rows.count }
    func tableView(_ table: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let text = NSTextField(labelWithString: rows[row])
        guard row == 6 else { return text }
        let cell = NSView(), delete = button("Delete row", 70, 0, width: 60)
        (text.frame, delete.frame.size.height) = (NSRect(x: 0, y: 0, width: 60, height: 17), 17)
        cell.addSubview(text)
        cell.addSubview(delete)
        return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) { note("selected \(list.selectedRow + 1)") }

    @objc private func told(_ order: Notification) {
        let order = order.object as? String ?? ""
        switch order {
        case "rename": buttons["Delete"]?.title = "Delete all 300 rows"
        case "move": buttons["Delete"]?.frame.origin.x += 12
        case "edited": window.isDocumentEdited = true
        case "other row": list.selectRowIndexes([8], byExtendingSelection: false)
        case "second window":
            let other = NSWindow(contentRect: NSRect(x: 60, y: 60, width: 300, height: 200), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            (other.title, other.isReleasedWhenClosed, second) = ("Second", false, other)
            other.makeKeyAndOrderFront(nil)
        case "chat": isChat = true
        case let order where order.hasPrefix("late "): window.late = Int(order.dropFirst(5)).map { .milliseconds($0) }
        case "insert": window.contentView?.addSubview(button("Inserted", 20, 344), positioned: .below, relativeTo: nil)
        case let order where order.hasPrefix("crowd "):
            self.crowd?.removeFromSuperview()
            let crowd = Crowd(Int(order.dropFirst("crowd ".count)) ?? 0) { [log] in log.mark("\($0) whole") }
            window.contentView?.addSubview(crowd, positioned: .below, relativeTo: nil)
            self.crowd = crowd
            window.makeFirstResponder(message)
        case "sliders":
            for slider in sliders { slider.doubleValue = 50 }
            page.evaluateJavaScript("reset()") { [weak self] _, _ in self?.note("told sliders") }
            return
        case "greyed out": for control in greyable { control.isEnabled = false }
        case "scrolled away":
            page.evaluateJavaScript("document.body.style.paddingBottom = '3000px'; scrollTo(0, 1500)") { [weak self] _, _ in self?.note("told scrolled away") }
        case "suggestions":
            page.evaluateJavaScript("suggest()") { [weak self] _, _ in self?.note("told suggestions") }
            return
        case "freeze":
            note("told freeze")
            sleep(6)
            return note("thawed")
        case "clear":
            window.late = nil
            for control in greyable { control.isEnabled = true }
            message.string = ""
            list.deselectAll(nil)
            list.scrollRowToVisible(0)
            window.isDocumentEdited = false
            second?.close()
            second = nil
            crowd?.removeFromSuperview()
            crowd = nil
            buttons.removeValue(forKey: "Inserted")?.removeFromSuperview()
            buttons["Delete"]?.title = "Delete"
            buttons["Delete"]?.frame.origin.x = 20
            if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel) }
            page.evaluateJavaScript("document.getElementById('suggestions')?.remove(); document.body.style.paddingBottom = ''") { [weak self] _, _ in self?.note("told clear") }
            return
        default: return
        }
        note("told \(order)")
    }
}

func argument(_ name: String) -> String? {
    let arguments = CommandLine.arguments
    return arguments.firstIndex(of: "--\(name)").flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
}

let written = FixtureLog(path: argument("log") ?? "/dev/null")
let app = NSApplication.shared
let delegate: NSApplicationDelegate = if let plan = argument("watch") {
    Watched(
        log: written, plan: URL(filePath: plan), place: argument("place") ?? "back", page: argument("page").map { URL(filePath: $0) },
        isAwake: CommandLine.arguments.contains("--awake"))
} else if argument("scene") == "music" {
    Scene(log: written)
} else if argument("scene") == "youtube" {
    Tube(log: written)
} else if argument("scene") == "form", let layout = argument("layout") {
    Form(log: written, layout: URL(filePath: layout))
} else if argument("scene") == "heavy" {
    Heavy(
        log: written, shape: argument("shape") ?? "wide", count: argument("count").flatMap(Int.init) ?? 4_000,
        delay: argument("delay").map { $0.split(separator: "-").compactMap { Double($0).map { $0 / 1_000 } } }.flatMap { $0.count == 2 ? $0[0]...$0[1] : nil })
} else {
    Fixture(log: written)
}
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
