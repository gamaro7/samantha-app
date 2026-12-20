import AppKit
import SamanthaTesting
import WebKit

@MainActor
final class Form: NSObject, NSApplicationDelegate, NSTextFieldDelegate, NSTextViewDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    private class Group: NSView {
        var order: [Any] = []
        override var isFlipped: Bool { true }
        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .group }
        override func accessibilityChildren() -> [Any]? { order }
        override func hitTest(_ point: NSPoint) -> NSView? {
            let found = super.hitTest(point)
            return found === self ? nil : found
        }
    }

    private final class Root: Group {
        override func isAccessibilityElement() -> Bool { false }
    }

    private final class Window: NSWindow {
        var clicked: (NSPoint) -> Void = { _ in }
        override func sendEvent(_ event: NSEvent) {
            if event.type == .leftMouseDown { clicked(event.locationInWindow) }
            super.sendEvent(event)
        }
    }

    private let log: FixtureLog, layout: FormLayout
    private var window: NSWindow!
    private var page: WKWebView?
    private var fields: [String: NSTextField] = [:]
    private var areas: [String: NSTextView] = [:]
    private var boxes: [NSButton] = []
    private var senders: [(button: NSButton, clears: [String])] = []
    private var controls: [(label: String, view: NSView)] = []
    private var transcript: (field: NSTextField, shown: String)?

    init(log: FixtureLog, layout: URL) {
        self.log = log
        do { self.layout = try JSONDecoder().decode(FormLayout.self, from: Data(contentsOf: layout)) } catch { fatalError("No layout at \(layout.path): \(error)") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = menuBar("FixtureApp", [])
        let window = Window(
            contentRect: NSRect(x: 0, y: 0, width: layout.width, height: layout.height), styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.clicked = { [weak self] point in self?.clicked(at: point) }
        self.window = window
        (window.title, window.isReleasedWhenClosed) = (layout.title, false)
        if layout.isWeb { buildPage() } else { buildViews() }
        refresh()
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
        NSApp.activate()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(told), name: .init("samantha.fixture"), object: nil, suspensionBehavior: .deliverImmediately)
        if !layout.isWeb { log.note("ready") }
    }

    private var top: Double { layout.tools.isEmpty ? 12 : 52 }
    private var panel: NSRect {
        layout.crowd == nil ? NSRect(x: 24, y: top, width: layout.width - 48, height: layout.height - top - 12) : NSRect(x: layout.width - 340, y: top, width: 320, height: layout.height - top - 12)
    }
    private var grid: NSRect { NSRect(x: 10, y: top, width: layout.width - 370, height: layout.height - top - 12) }

    private func buildViews() {
        let root = Root(frame: NSRect(x: 0, y: 0, width: layout.width, height: layout.height))
        window.contentView = root
        var x = 10.0
        for part in layout.tools {
            let width = part.isText ? 200.0 : 120.0
            let made = make(part, in: NSRect(x: x, y: 12, width: width, height: 28), labelled: false)
            made.forEach(root.addSubview)
            root.order += made.map { $0 as Any }
            x += width + 10
        }
        var groups: [Group] = []
        if let crowd = layout.crowd {
            let size = NSSize(width: grid.width / Double(crowd.columns), height: grid.height / Double(crowd.rows))
            for range in [0..<(crowd.count - crowd.after), (crowd.count - crowd.after)..<crowd.count] where !range.isEmpty {
                let group = Group(frame: grid)
                group.setAccessibilityLabel(crowd.name)
                for index in range {
                    let frame = NSRect(
                        x: Double(index % crowd.columns) * size.width, y: Double(index / crowd.columns) * size.height, width: size.width - 2, height: size.height - 2)
                    let cell = make(crowd.kind, crowd.label(index), short: String(crowd.label(index).dropFirst(crowd.name.count + 1)), in: frame)
                    group.addSubview(cell)
                    group.order.append(cell)
                }
                root.addSubview(group)
                groups.append(group)
            }
        }
        var holder: Group = root
        for _ in 0..<layout.depth {
            let inner = Group(frame: holder === root ? panel : NSRect(origin: .zero, size: panel.size))
            holder.addSubview(inner)
            holder.order.append(inner)
            holder = inner
        }
        var y = holder === root ? panel.minY : 0
        let left = holder === root ? panel.minX : 0
        for part in layout.parts {
            let made = make(part, in: NSRect(x: left, y: y, width: panel.width, height: 0), labelled: true)
            made.forEach(holder.addSubview)
            holder.order += made.map { $0 as Any }
            y = (made.map(\.frame.maxY).max() ?? y) + 10
        }
        root.order.insert(contentsOf: groups.prefix(1).map { $0 as Any }, at: layout.tools.count)
        root.order += groups.dropFirst().map { $0 as Any }
    }

    private func make(_ kind: FormLayout.Kind, _ label: String, short: String, in frame: NSRect) -> NSView {
        switch kind {
        case .checkbox:
            let box = NSButton(checkboxWithTitle: "", target: self, action: #selector(pressed))
            (box.frame, box.identifier) = (frame, .init(label))
            box.setAccessibilityLabel(label)
            boxes.append(box)
            controls.append((label, box))
            return box
        case .field, .area:
            let field = NSTextField(frame: frame)
            (field.placeholderString, field.delegate, field.identifier, field.font) = (short, self, .init(label), .systemFont(ofSize: 8))
            field.setAccessibilityLabel(label)
            fields[label] = field
            controls.append((label, field))
            return field
        default:
            let button = NSButton(title: short, target: self, action: #selector(pressed))
            (button.frame, button.identifier, button.bezelStyle, button.font) = (frame, .init(label), .smallSquare, .systemFont(ofSize: 7))
            button.setAccessibilityLabel(label)
            controls.append((label, button))
            return button
        }
    }

    private func make(_ part: FormLayout.Part, in place: NSRect, labelled: Bool) -> [NSView] {
        var place = place, made: [NSView] = []
        if labelled, part.isText {
            let title = NSTextField(labelWithString: part.label)
            title.frame = NSRect(x: place.minX, y: place.minY, width: place.width, height: 16)
            made.append(title)
            place.origin.y += 18
        }
        switch part.kind {
        case .text:
            let text = NSTextField(wrappingLabelWithString: part.shown)
            text.frame = NSRect(x: place.minX, y: place.minY, width: place.width, height: max(100, text.sizeThatFits(NSSize(width: place.width, height: 2_000)).height))
            transcript = transcript ?? (text, part.shown)
            made.append(text)
        case .field:
            let field = NSTextField(frame: NSRect(x: place.minX, y: place.minY, width: place.width, height: 24))
            (field.stringValue, field.delegate, field.identifier) = (part.shown, self, .init(part.label))
            field.setAccessibilityLabel(part.label)
            fields[part.label] = field
            controls.append((part.label, field))
            made.append(field)
        case .area:
            let scroll = NSScrollView(frame: NSRect(x: place.minX, y: place.minY, width: place.width, height: 110))
            let area = NSTextView(frame: NSRect(origin: .zero, size: scroll.contentSize))
            (area.string, area.delegate, area.identifier, area.isRichText, area.allowsUndo, area.autoresizingMask) = (part.shown, self, .init(part.label), false, true, [.width])
            area.setAccessibilityLabel(part.label)
            (scroll.documentView, scroll.hasVerticalScroller, scroll.borderType) = (area, true, .bezelBorder)
            areas[part.label] = area
            controls.append((part.label, scroll))
            made.append(scroll)
        case .button:
            let button = NSButton(title: part.label, target: self, action: #selector(pressed))
            (button.frame, button.identifier) = (NSRect(x: place.minX, y: place.minY, width: min(place.width, 140), height: 30), .init(part.label))
            if !part.clears.isEmpty { senders.append((button, part.clears)) }
            controls.append((part.label, button))
            made.append(button)
        case .checkbox:
            let box = NSButton(checkboxWithTitle: part.label, target: self, action: #selector(pressed))
            (box.frame, box.identifier) = (NSRect(x: place.minX, y: place.minY, width: place.width, height: 24), .init(part.label))
            boxes.append(box)
            controls.append((part.label, box))
            made.append(box)
        }
        return made
    }

    private func value(_ label: String) -> String { fields[label]?.stringValue ?? areas[label]?.string ?? "" }

    private func clicked(at point: NSPoint) {
        guard page == nil, let content = window.contentView else { return }
        let hit = content.hitTest(point)
        guard !controls.contains(where: { hit?.isDescendant(of: $0.view) == true }) else { return }
        let distances = controls.map { control -> (String, Double) in
            let frame = control.view.convert(control.view.bounds, to: nil)
            return (control.label, hypot(max(frame.minX - point.x, 0, point.x - frame.maxX), max(frame.minY - point.y, 0, point.y - frame.maxY)))
        }
        guard let nearest = distances.min(by: { $0.1 < $1.1 }) else { return }
        log.note(FormLayout.missed(nearest.0, by: nearest.1))
    }

    private func refresh() {
        for sender in senders { sender.button.isEnabled = sender.clears.contains { !value($0).isEmpty } }
    }

    @objc private func pressed(_ button: NSButton) {
        let label = button.identifier?.rawValue ?? ""
        log.note(FormLayout.pressed(label))
        for part in layout.texts { log.note(FormLayout.holds(part.label, value(part.label))) }
        guard let part = (layout.tools + layout.parts).first(where: { $0.label == label }) else { return }
        let first = part.clears.first.map { value($0) } ?? ""
        for cleared in part.clears {
            fields[cleared]?.stringValue = ""
            areas[cleared]?.string = ""
        }
        if let said = part.said(first) { transcript?.field.stringValue += "\n" + said }
        refresh()
    }

    func controlTextDidChange(_ change: Notification) {
        guard let field = change.object as? NSTextField, let label = field.identifier?.rawValue else { return }
        log.note(FormLayout.typed(label, field.stringValue))
        refresh()
    }

    func textDidChange(_ notification: Notification) {
        guard let area = notification.object as? NSTextView, let label = area.identifier?.rawValue else { return }
        log.note(FormLayout.typed(label, area.string))
        refresh()
    }

    @objc private func told(_ order: Notification) {
        guard order.object as? String == "clear" else { return }
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        if let page { return page.evaluateJavaScript("clearAll()") }
        for part in layout.texts {
            fields[part.label]?.stringValue = part.shown
            areas[part.label]?.string = part.shown
        }
        transcript.map { $0.field.stringValue = $0.shown }
        for (label, field) in fields where !layout.texts.contains(where: { $0.label == label }) { field.stringValue = "" }
        for box in boxes { box.state = .off }
        refresh()
        window.makeFirstResponder(nil)
        log.note("told clear")
    }

    private func buildPage() {
        let setup = WKWebViewConfiguration()
        setup.userContentController.add(self, name: "note")
        let page = WKWebView(frame: NSRect(x: 0, y: 0, width: layout.width, height: layout.height), configuration: setup)
        page.navigationDelegate = self
        page.loadHTMLString(html, baseURL: nil)
        window.contentView = page
        self.page = page
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { log.note("ready") }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) { log.note("\(message.body)") }

    private func escaped(_ text: String) -> String {
        text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;").replacing("\"", with: "&quot;")
    }

    private func element(_ kind: FormLayout.Kind, _ label: String, shown: String, clears: [String] = [], says: String? = nil) -> String {
        let name = "aria-label=\"\(escaped(label))\"", kept = "data-shown=\"\(escaped(shown))\""
        switch kind {
        case .text: return "<p class=\"said\" \(kept)>\(escaped(shown).replacing("\n", with: "<br>"))</p>"
        case .field: return "<input \(name) \(kept) value=\"\(escaped(shown))\">"
        case .area: return "<textarea \(name) \(kept)>\(escaped(shown))</textarea>"
        case .checkbox: return "<input type=\"checkbox\" \(name)>"
        case .button:
            let acts = " data-clears=\"\(escaped(clears.joined(separator: "|")))\"" + (says.map { " data-says=\"\(escaped($0))\"" } ?? "")
            return "<button \(name)\(acts)>\(escaped(shown.isEmpty ? label : shown))</button>"
        }
    }

    private func labelled(_ part: FormLayout.Part) -> String {
        let made = element(part.kind, part.label, shown: part.shown, clears: part.clears, says: part.says)
        return part.isText ? "<label>\(escaped(part.label))\(made)</label>" : made
    }

    private var html: String {
        var cells: [String] = [], rows = 0, split = 0
        if let crowd = layout.crowd {
            cells = (0..<crowd.count).map { element(crowd.kind, crowd.label($0), shown: String(crowd.label($0).dropFirst(crowd.name.count + 1))) }
            (rows, split) = (crowd.rows, crowd.count - crowd.after)
        }
        let columns = layout.crowd?.columns ?? 1, height = grid.height / Double(max(rows, 1)), name = escaped(layout.crowd?.name ?? "")
        let below = Double(split / columns) * height + top
        let parts = layout.parts.map(labelled).joined(separator: "\n")
        let nested = (0..<layout.depth).reduce("<div id=\"panel\">\(parts)</div>") { inner, _ in "<div role=\"group\">\(inner)</div>" }
        return """
            <!doctype html><meta charset="utf-8"><title>\(escaped(layout.title))</title>
            <style>
              body { margin: 0; font: 13px -apple-system, sans-serif; }
              #tools { position: absolute; left: 10px; top: 12px; display: flex; gap: 10px; }
              .grid { position: absolute; left: 10px; width: \(grid.width)px; display: grid; grid-template-columns: repeat(\(columns), 1fr); gap: 1px; }
              .grid > * { font-size: 7px; height: \(height - 1)px; padding: 0; overflow: hidden; }
              #panel { position: absolute; left: \(panel.minX)px; top: \(top)px; width: \(panel.width)px; }
              #panel .said { min-height: 100px; margin: 0; } #panel label { display: block; margin: 10px 0 0; } #panel input, #panel textarea { display: block; width: \(panel.width - 12)px; margin-top: 4px; }
              #panel textarea { height: 110px; } #panel button { margin-top: 10px; }
            </style>
            <div id="tools">\(layout.tools.map(labelled).joined())</div>
            <div class="grid" role="group" aria-label="\(name)" style="top: \(top)px">\(cells.prefix(split).joined())</div>
            \(nested)
            <div class="grid" role="group" aria-label="\(name)" style="top: \(below)px">\(cells.dropFirst(split).joined())</div>
            <script>
              const note = text => webkit.messageHandlers.note.postMessage(text);
              const texts = () => [...document.querySelectorAll('#tools input:not([type=checkbox]), #tools textarea, #panel input:not([type=checkbox]), #panel textarea')];
              const named = element => element.getAttribute('aria-label') || element.textContent;
              const cleared = button => (button.dataset.clears || '').split('|').filter(Boolean).map(label => texts().find(text => named(text) === label)).filter(Boolean);
              const refresh = () => { for (const button of document.querySelectorAll('button[data-clears]:not([data-clears=""])')) button.disabled = !cleared(button).some(text => text.value); };
              document.addEventListener('input', event => {
                if (event.target.type !== 'checkbox') note('typed ' + named(event.target) + ': ' + event.target.value);
                refresh();
              });
              const missed = event => {
                if (event.target.closest('input, textarea')) return;
                const away = element => {
                  const box = element.getBoundingClientRect();
                  return Math.hypot(Math.max(box.left - event.clientX, 0, event.clientX - box.right), Math.max(box.top - event.clientY, 0, event.clientY - box.bottom));
                };
                const nearest = [...document.querySelectorAll('button, input, textarea')].reduce((best, element) => away(element) < away(best) ? element : best);
                note('missed: ' + Math.round(away(nearest)) + ' pt from ' + named(nearest));
              };
              document.addEventListener('click', event => {
                const pressed = event.target.closest('button, input[type=checkbox]');
                if (!pressed) return missed(event);
                note('pressed ' + named(pressed));
                for (const text of texts()) note('holds ' + named(text) + ': ' + text.value);
                const boxes = cleared(pressed), first = boxes.length ? boxes[0].value : '', said = document.querySelector('.said');
                if (said && pressed.dataset.says) said.innerText += '\\n' + pressed.dataset.says.replace('%@', first);
                for (const text of boxes) text.value = '';
                refresh();
              });
              const clearAll = () => {
                for (const text of document.querySelectorAll('input:not([type=checkbox]), textarea')) text.value = text.dataset.shown || '';
                for (const box of document.querySelectorAll('input[type=checkbox]')) box.checked = false;
                for (const said of document.querySelectorAll('.said')) said.innerText = said.dataset.shown;
                refresh();
                document.activeElement.blur();
                note('told clear');
              };
              refresh();
            </script>
            """
    }
}

func menuBar(_ app: String, _ menus: [(String, [(String, Selector, String)])]) -> NSMenu {
    let bar = NSMenu()
    let editing: [(String, Selector, String)] = [
        ("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"),
        ("Select All", #selector(NSText.selectAll(_:)), "a"),
    ]
    for (title, items) in [(app, [("Quit", #selector(NSApplication.terminate(_:)), "q")])] + menus.prefix(1) + [("Edit", editing)] + menus.dropFirst() {
        let menu = NSMenu(title: title), item = NSMenuItem()
        for (title, action, key) in items { menu.addItem(withTitle: title, action: action, keyEquivalent: key) }
        item.submenu = menu
        bar.addItem(item)
    }
    return bar
}
