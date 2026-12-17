import CoreGraphics
import Foundation

/// The contents of a window, as macOS accessibility describes them. Numbers, names and everything the gate has to know
/// about a control are worked out here, away from any real app, so they can be tested.
public struct ScreenTree: Sendable {
    public struct Node: Equatable, Sendable {
        /// As macOS names it: `AXButton`.
        public var role: String
        public var subrole: String
        public var title: String
        public var description: String
        public var placeholder: String
        public var help: String
        public var value: String?
        public var frame: CGRect
        public var isEnabled: Bool
        /// A page, or the file an icon stands for.
        public var url: URL?
        public fileprivate(set) var parent: Int?
        public fileprivate(set) var children: [Int] = []

        public init(
            _ role: String, subrole: String = "", title: String = "", description: String = "", placeholder: String = "", help: String = "",
            value: String? = nil, frame: CGRect = .zero, isEnabled: Bool = true, url: URL? = nil
        ) {
            (self.role, self.subrole, self.title, self.description) = (role, subrole, title, description)
            (self.placeholder, self.help, self.value, self.frame) = (placeholder, help, value, frame)
            (self.isEnabled, self.url) = (isEnabled, url)
        }

        /// Something that asks a question, in the window or as a window of its own.
        public var isDialog: Bool { ScreenTree.dialogs.contains(role) || ScreenTree.dialogs.contains(subrole) }
    }

    private static let dialogs: Set<String> = ["AXSheet", "AXPopover", "AXDialog", "AXSystemDialog", "AXApplicationDialog", "AXApplicationAlertDialog", "AXApplicationAlert"]

    public private(set) var nodes: [Node] = []
    public var focused: Int?
    /// The one macOS says Return presses.
    public var defaultButton: Int?
    /// False when only a part of it was read.
    public var isWhole = true

    public init() {}

    @discardableResult
    public mutating func add(_ node: Node, to parent: Int? = nil) -> Int {
        var node = node
        (node.parent, node.children) = (parent, [])
        nodes.append(node)
        if let parent { nodes[parent].children.append(nodes.count - 1) }
        return nodes.count - 1
    }

    /// Nearest first.
    func ancestors(_ index: Int) -> [Int] {
        var found: [Int] = [], next = nodes[index].parent
        while let parent = next { (found, next) = (found + [parent], nodes[parent].parent) }
        return found
    }

    // MARK: - Names

    private static let roles = [
        "AXButton": "button", "AXLink": "link", "AXTextField": "text field", "AXTextArea": "text area", "AXComboBox": "combo box",
        "AXCheckBox": "checkbox", "AXRadioButton": "radio button", "AXPopUpButton": "pop-up button", "AXMenuButton": "menu button",
        "AXSlider": "slider", "AXIncrementor": "stepper", "AXDisclosureTriangle": "disclosure triangle", "AXMenuItem": "menu item",
        "AXMenuBarItem": "menu", "AXRow": "row", "AXCell": "cell", "AXImage": "image", "AXHeading": "heading", "AXStaticText": "text",
        "AXColorWell": "color", "AXScrollBar": "scroll bar", "AXDateField": "date", "AXTimeField": "time", "AXGroup": "group",
    ]
    private static let subroles = [
        "AXSearchField": "search field", "AXSwitch": "switch", "AXToggle": "switch", "AXTabButton": "tab", "AXCloseButton": "button",
    ]

    public func role(_ index: Int) -> String {
        let node = nodes[index]
        if node.role == "AXWebArea" { return Snapshot.page }
        return Self.subroles[node.subrole] ?? Self.roles[node.role] ?? node.role.replacing("AX", with: "").lowercased()
    }

    /// Things that do something when pressed.
    private static let pressable: Set<String> = [
        "button", "link", "checkbox", "switch", "radio button", "tab", "pop-up button", "menu button", "disclosure triangle", "menu item", "menu",
        "color", "stepper",
    ]
    private static let fields: Set<String> = ["text field", "text area", "search field", "combo box", "slider", "date", "time"]
    private static let texts: Set<String> = ["text", "heading"]

    /// What the text inside it says.
    private func innerText(_ index: Int, limit: Int = 2_000) -> String {
        var words: [String] = [], length = 0, queue = nodes[index].children[...]
        while let next = queue.popFirst(), length < limit {
            let node = nodes[next]
            // Finder shows the name of a file as a field.
            let isText = Self.texts.contains(role(next)) || role(index) == "row" && node.role == "AXTextField" && node.subrole != "AXSecureTextField"
            let text = isText ? node.value ?? node.title : node.role == "AXImage" ? node.description : ""
            if text.isEmpty { queue = node.children[...] + queue } else { words.append(text); length += text.count }
        }
        return words.joined(separator: " ")
    }

    /// The names an app gives it, the clearest first.
    private func names(_ index: Int) -> [String] {
        let node = nodes[index], role = role(index)
        var names = [node.title, node.description]
        if Self.texts.contains(role) { names.insert(node.value ?? "", at: 0) }
        if !Self.fields.contains(role), !Self.texts.contains(role) { names.append(innerText(index)) }
        names += [node.placeholder, node.help, node.url.map(\.lastPathComponent) ?? ""]
        if let special = ["AXCloseButton": "Close", "AXMinimizeButton": "Minimize", "AXZoomButton": "Zoom", "AXFullScreenButton": "Full screen"][node.subrole] {
            names.insert(special, at: 0)
        }
        return names.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !$0.isEmpty }
    }

    public func label(_ index: Int) -> String { names(index).first ?? "" }

    /// A window, page or other area without a meaning of its own: whatever is drawn there can't be read.
    public func isBlank(_ index: Int) -> Bool { Self.roles[nodes[index].role] == nil }

    // MARK: - For the gate

    private func isArea(_ index: Int) -> Bool { ["AXWindow", "AXWebArea", "AXApplication"].contains(nodes[index].role) }

    public func isWeb(_ index: Int) -> Bool { nodes[index].role == "AXWebArea" || ancestors(index).contains { nodes[$0].role == "AXWebArea" } }

    public var hasPage: Bool { nodes.contains { $0.role == "AXWebArea" } }

    /// The address of the page. With a page inside a page, the outer one.
    public var page: URL? { nodes.first { $0.role == "AXWebArea" }?.url }

    /// What a click on this really presses: for the text or picture inside a button, the button.
    public func pressed(_ index: Int) -> Int {
        if Self.pressable.contains(role(index)) || Self.fields.contains(role(index)) { return index }
        for above in ancestors(index).prefix(8) {
            if isArea(above) || nodes[above].isDialog { break }
            if Self.pressable.contains(role(above)) { return above }
        }
        return index
    }

    /// Whether it does something by itself when it is clicked.
    public func isControl(_ index: Int) -> Bool { Self.pressable.contains(role(index)) || Self.fields.contains(role(index)) }

    /// The name that says most about what it does.
    private func tellingLabel(_ index: Int) -> String {
        let role = role(index), names = names(index)
        var label = names.first ?? ""
        if Self.fields.contains(role) {
            // "Password" may be only the grey hint of a field called "Field 2".
            label = names.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ")
        } else if !Self.texts.contains(role), let telling = names.first(where: { Risk.of(label: $0, nearby: "") != nil && Risk.of(label: $0, nearby: "") != .unclear }) {
            // A button titled "X" can be described as "Delete conversation".
            label = telling
        }
        return label
    }

    public func target(_ index: Int) -> ActionContext.Target {
        var target = bareTarget(index)
        (target.nearby, target.further, target.isCut) = surroundings(index)
        return target
    }

    /// Without the text around it.
    private func bareTarget(_ index: Int) -> ActionContext.Target {
        let role = role(index)
        var target = ActionContext.Target(role, tellingLabel(index), isSecure: nodes[index].subrole == "AXSecureTextField", isWeb: isWeb(index))
        if Self.fields.contains(role), !SafetyGate.isPassword(target, evenShown: true) { target.value = nodes[index].value }
        return target
    }

    /// The texts of the dialog it is in, or of the closest group that has any, and then of the groups around that one.
    /// Never the names of other controls.
    private func surroundings(_ index: Int) -> (near: String, far: String, isCut: Bool) {
        let above = ancestors(index)
        if let dialog = above.first(where: { nodes[$0].isDialog }) {
            let (text, isCut) = texts(in: dialog, except: [index])
            return ([nodes[dialog].title, nodes[dialog].description, text].filter { !$0.isEmpty }.joined(separator: " "), "", isCut || !isWhole)
        }
        let groups = above.prefix(6).filter { !isArea($0) }
        var near = (text: "", isCut: false), closest = index
        for group in groups {
            let found = texts(in: group, except: [index])
            if found.text.count >= 12 { (near, closest) = (found, group); break }
        }
        let far = groups.last.map { $0 == closest ? ("", false) : texts(in: $0, except: [index, closest]) } ?? ("", false)
        return (near.text, far.0, near.isCut || far.1 || !isWhole)
    }

    /// Long enough for the small print of any dialog.
    private static let enough = 8_000

    private func texts(in group: Int, except: Set<Int>) -> (text: String, isCut: Bool) {
        var found: [String] = [], length = 0, queue = nodes[group].children[...]
        while let next = queue.popFirst() {
            guard !except.contains(next) else { continue }
            if Self.texts.contains(role(next)) {
                let text = label(next)
                found.append(text)
                length += text.count + 1
                if length > Self.enough { return (String(found.joined(separator: " ").prefix(Self.enough)), true) }
            } else if !Self.pressable.contains(role(next)), !Self.fields.contains(role(next)) {
                queue = nodes[next].children[...] + queue
            }
        }
        return (found.joined(separator: " "), false)
    }

    /// Everything it says, for `read`: what is written in a field, or all the text in a page. Never a password.
    public func text(of index: Int) -> String {
        if Self.fields.contains(role(index)) { return bareTarget(index).value ?? "" }
        var found = "", last: Int?, queue = [index]
        while let next = queue.popLast() {
            let text = Self.texts.contains(role(next)) ? nodes[next].value ?? nodes[next].title : nodes[next].role == "AXImage" ? nodes[next].description : ""
            if text.isEmpty { queue += nodes[next].children.reversed(); continue }
            if !found.isEmpty { found += last == nodes[next].parent ? " " : "\n" }
            found += text
            last = nodes[next].parent
        }
        return found.isEmpty ? label(index) : found
    }

    /// The button that Return presses while `index` has the keyboard. In a web page nothing says which one that is. A
    /// risky one anywhere around a form counts. Without one it has to be the only button there is.
    public func defaultButton(from index: Int?) -> Int? {
        if let defaultButton { return defaultButton }
        guard let index, isWeb(index) else { return nil }
        // Return in these is for the button beside them, not for "Upgrade" at the top of the page.
        let words = Words.normalized(label(index))
        let isAlone = ["text area", "search field"].contains(role(index)) || ["search", "find", "filter"].contains(words.first) || !Self.messageWords.isDisjoint(with: words)
        var seen: [Int] = []
        for group in ancestors(index).prefix(8) where nodes[group].role != "AXWindow" {
            let buttons = inside(group).filter { role($0) == "button" && nodes[$0].isEnabled }
            let risks = buttons.filter { !seen.contains($0) }.map { (button: $0, risk: Risk.of(label: tellingLabel($0), nearby: "")) }
            for risk in Risk.order where risk != .unclear {
                if let found = risks.first(where: { $0.risk == risk }) { return found.button }
            }
            seen = buttons
            if isAlone, !seen.isEmpty { break }
        }
        return seen.count == 1 ? seen[0] : nil
    }

    private func inside(_ group: Int) -> [Int] {
        var found: [Int] = [], queue = nodes[group].children[...]
        while let next = queue.popFirst() {
            found.append(next)
            queue = nodes[next].children[...] + queue
        }
        return found
    }

    /// Everyone in the address fields of a new message: "To", "Cc" and "Bcc".
    public var addressees: [String] {
        nodes.indices.flatMap { index -> [String] in
            guard Self.fields.contains(role(index)), let first = Words.normalized(label(index)).first, ["to", "cc", "bcc"].contains(first) else { return [] }
            let value = nodes[index].value ?? innerText(index)
            let names = value.split { ",;\n\u{FFFC}".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            // A name drawn as a small capsule has no text.
            return value.contains("\u{FFFC}") ? names + [ActionContext.unreadable] : names
        }
    }

    private static let messageWords: Set<String> = ["message", "reply", "prompt", "ask", "chat", "compose", "comment", "body", "anything", "follow", "composer", "answer"]
    private static let otherWords: Set<String> = [
        "search", "find", "filter", "address", "url", "subject", "to", "cc", "bcc", "title", "name", "editor", "terminal", "replace", "rename", "command",
    ]

    /// The field a message would be written in. Never a search or address field, and never the code in an editor.
    /// Nil when nothing looks like one.
    public func messageField() -> Int? {
        func score(_ index: Int) -> Int? {
            let node = nodes[index], role = role(index)
            guard ["text area", "text field", "combo box"].contains(role), node.isEnabled, node.frame.width >= 40, node.frame.height >= 10 else { return nil }
            let target = bareTarget(index), first = Words.normalized(target.label), words = Set(first)
            // "Terminal 1, chat-server" isn't a chat.
            guard !SafetyGate.isPassword(target, evenShown: true), first.first != "terminal" else { return nil }
            if !words.isDisjoint(with: Self.messageWords) { return 4 }
            if !words.isDisjoint(with: Self.otherWords) { return nil }
            return (role == "text area" ? 2 : 0) + (index == focused ? 1 : 0)
        }
        let found = nodes.indices.compactMap { index in score(index).map { (index: index, score: $0, bottom: nodes[index].frame.maxY) } }
        // The one to write a new message in is usually the lowest.
        return found.filter { $0.score > 0 }.max { ($0.score, $0.bottom) < ($1.score, $1.bottom) }?.index
    }

    /// The file an icon or a row stands for.
    public func file(_ index: Int) -> URL? {
        if let url = nodes[index].url, url.isFileURL { return url }
        for other in inside(index) + ancestors(index).prefix(3) {
            if let url = nodes[other].url, url.isFileURL { return url }
        }
        return nil
    }

    // MARK: - For the AI, and for "show numbers"

    /// Numbers what can be used in `area`. `order[0]` is number 1.
    public func snapshot(app: String, window: String, area: CGRect) -> (snapshot: Snapshot, order: [Int]) {
        // While a sheet is open, nothing behind it can be used.
        let top = nodes.indices.last { nodes[$0].role == "AXSheet" }
        var strong: [Int] = [], weak: [Int] = [], places: [Int: Int] = [:]
        var queue = top.map { [$0] } ?? nodes.indices.filter { nodes[$0].parent == nil }.reversed()
        // Depth first, in the order the app gives, which is the order people read in.
        while let next = queue.popLast() {
            let role = role(next), frame = nodes[next].frame
            places[next] = places.count
            if next == focused || frame.width >= 4 && frame.height >= 4 && frame.intersects(area) {
                if Self.pressable.contains(role) || Self.fields.contains(role) {
                    // A file's name in a list is a field as well. Its row already stands for it.
                    let isName = role == "text field" && next != focused && ancestors(next).prefix(3).contains { self.role($0) == "row" }
                    if !isName { strong.append(next) }
                } else if ["row", "cell", "image"].contains(role), !label(next).isEmpty, !isInside(next, weak.last) {
                    weak.append(next)
                }
            }
            // What a button consists of isn't a control of its own.
            if !Self.pressable.contains(role) { queue += nodes[next].children.reversed() }
        }
        let page = top == nil ? nodes.firstIndex { $0.role == "AXWebArea" } : nil, room = Snapshot.maxControls - (page == nil ? 0 : 1)
        var chosen = Array(strong.prefix(room))
        chosen += weak.prefix(room - chosen.count)
        if let focused, strong.contains(focused), !chosen.contains(focused) { chosen[chosen.count - 1] = focused }
        chosen.sort { places[$0]! < places[$1]! }
        // The page itself comes last, so that all of it can be read.
        if let page { chosen.append(page) }
        let controls = chosen.enumerated().map { number, index in
            Snapshot.Control(number + 1, role(index), label(index), value: shown(index), isEnabled: nodes[index].isEnabled)
        }
        let number = focused.flatMap(chosen.firstIndex(of:)).map { $0 + 1 }
        return (Snapshot(app: app, window: window, focused: number, controls: controls), chosen)
    }

    private func isInside(_ index: Int, _ other: Int?) -> Bool { other.map(ancestors(index).contains) ?? false }

    private func shown(_ index: Int) -> String? {
        switch role(index) {
        case "checkbox", "switch", "radio button", "tab": nodes[index].value.flatMap { ["1": "on", "0": "off", "2": "mixed"][$0] }
        case "pop-up button", "slider", "stepper": nodes[index].value
        default: bareTarget(index).value
        }
    }
}
