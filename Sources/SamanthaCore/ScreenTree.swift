import CoreGraphics
import Foundation

public struct ScreenTree: Sendable {
    public struct Node: Equatable, Sendable {
        public var role: String
        public var subrole: String
        public var title: String
        public var description: String
        public var placeholder: String
        var help: String
        public var value: String?
        public var frame: CGRect
        var isEnabled: Bool
        var url: URL?
        package fileprivate(set) var parent: Int?
        fileprivate(set) var children: [Int] = []

        public init(
            _ role: String, subrole: String = "", title: String = "", description: String = "", placeholder: String = "", help: String = "",
            value: String? = nil, frame: CGRect = .zero, isEnabled: Bool = true, url: URL? = nil
        ) {
            (self.role, self.subrole, self.title, self.description) = (role, subrole, title, description)
            (self.placeholder, self.help, self.value, self.frame) = (placeholder, help, value, frame)
            (self.isEnabled, self.url) = (isEnabled, url)
        }

        public var isDialog: Bool { ScreenTree.dialogs.contains(role) || ScreenTree.dialogs.contains(subrole) }
    }

    private static let dialogs: Set<String> = ["AXSheet", "AXPopover", "AXDialog", "AXSystemDialog", "AXApplicationDialog", "AXApplicationAlertDialog", "AXApplicationAlert"]

    public private(set) var nodes: [Node] = []
    public var focused: Int?
    public var defaultButton: Int?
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

    func ancestors(_ index: Int) -> [Int] {
        var found: [Int] = [], next = nodes[index].parent
        while let parent = next { (found, next) = (found + [parent], nodes[parent].parent) }
        return found
    }

    private static let roles = [
        "AXButton": "button", "AXLink": "link", "AXTextField": "text field", "AXTextArea": "text area", "AXComboBox": "combo box",
        "AXCheckBox": "checkbox", "AXRadioButton": "radio button", "AXPopUpButton": "pop-up button", "AXMenuButton": "menu button",
        "AXSlider": "slider", "AXIncrementor": "stepper", "AXDisclosureTriangle": "disclosure triangle", "AXMenuItem": "menu item",
        "AXMenuBarItem": "menu", "AXRow": "row", "AXCell": "cell", "AXImage": "image", "AXHeading": "heading", "AXStaticText": "text",
        "AXColorWell": "color", "AXScrollBar": "scroll bar", "AXDateField": "date", "AXTimeField": "time", "AXGroup": "group",
    ]
    private static let subroles = [
        "AXSearchField": "search field", "AXSwitch": "switch", "AXToggle": "switch", "AXTabButton": "tab", "AXCloseButton": "button",
        "AXApplicationDockItem": "button", "AXFolderDockItem": "button", "AXMinimizedWindowDockItem": "button", "AXDocumentDockItem": "dock item",
    ]

    public func role(_ index: Int) -> String {
        let node = nodes[index]
        if node.role == "AXWebArea" { return Snapshot.page }
        if ["AXTextField", "AXComboBox"].contains(node.role), node.subrole.isEmpty, isInSearchArea(index) { return "search field" }
        return Self.subroles[node.subrole] ?? Self.roles[node.role] ?? node.role.replacing("AX", with: "").lowercased()
    }

    private func isInSearchArea(_ index: Int) -> Bool {
        let above = ancestors(index).prefix(8).prefix { !isArea($0) && !nodes[$0].isDialog }
        return above.contains { nodes[$0].subrole == "AXLandmarkSearch" }
    }

    private static let pressable: Set<String> = [
        "button", "link", "checkbox", "switch", "radio button", "tab", "pop-up button", "menu button", "disclosure triangle", "menu item", "menu",
        "color", "stepper",
    ]
    private static let fields = ActionContext.Target.textRoles.union(["slider"])
    private static let movesAlone: Set<String> = ["AXSlider", "AXProgressIndicator", "AXLevelIndicator", "AXBusyIndicator"]
    private static let texts: Set<String> = ["text", "heading"]

    private func innerText(_ index: Int, limit: Int = 2_000) -> String {
        var words: [String] = [], length = 0, queue = nodes[index].children[...]
        while let next = queue.popFirst(), length < limit {
            let node = nodes[next]
            let isText = Self.texts.contains(role(next)) || role(index) == "row" && node.role == "AXTextField" && node.subrole != "AXSecureTextField"
            let text = isText ? node.value ?? node.title : node.role == "AXImage" ? node.description : ""
            if text.isEmpty { queue = node.children[...] + queue } else { words.append(text); length += text.count }
        }
        return words.joined(separator: " ")
    }

    private func names(_ index: Int) -> [String] {
        let node = nodes[index], role = role(index)
        var names = node.title.count == 1 && node.description.count > 1 ? [node.description, node.title] : [node.title, node.description]
        if Self.texts.contains(role) { names.insert(node.value ?? "", at: 0) }
        if !Self.fields.contains(role), !Self.texts.contains(role) { names.append(innerText(index)) }
        names += [node.placeholder, node.help, node.url.map(\.lastPathComponent) ?? ""]
        if let special = ["AXCloseButton": "Close", "AXMinimizeButton": "Minimize", "AXZoomButton": "Zoom", "AXFullScreenButton": "Full screen"][node.subrole] {
            names.insert(special, at: 0)
        }
        return names.map { Self.withoutIcons($0).split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !$0.isEmpty }
    }

    private static func withoutIcons(_ name: String) -> String {
        String(String.UnicodeScalarView(name.unicodeScalars.filter { $0.properties.generalCategory != .privateUse }))
    }

    public func label(_ index: Int) -> String { names(index).first ?? "" }

    private func isBlank(_ index: Int) -> Bool { Self.roles[nodes[index].role] == nil && Self.subroles[nodes[index].subrole] == nil }

    public func pressedTarget(_ pressed: Int, at spot: CGPoint? = nil) -> ActionContext.Target? { isBlank(pressed) ? nil : target(pressed, at: spot) }

    private func isArea(_ index: Int) -> Bool { ["AXWindow", "AXWebArea", "AXApplication"].contains(nodes[index].role) }

    public func isWeb(_ index: Int) -> Bool { nodes[index].role == "AXWebArea" || ancestors(index).contains { nodes[$0].role == "AXWebArea" } }

    public var hasPage: Bool { nodes.contains { $0.role == "AXWebArea" } }

    public var page: URL? { nodes.first { $0.role == "AXWebArea" }?.url }

    public func pressed(_ index: Int) -> Int {
        if Self.pressable.contains(role(index)) || Self.fields.contains(role(index)) { return index }
        for above in ancestors(index).prefix(8) {
            if isArea(above) || nodes[above].isDialog { break }
            if Self.pressable.contains(role(above)) { return above }
        }
        return index
    }

    static func isSearch(_ role: String, _ words: [String]) -> Bool { role == "search field" || ["search", "find", "filter"].contains(words.first) }

    public func isInField(_ index: Int) -> Bool { ([index] + ancestors(index)).contains { ActionContext.Target.textRoles.contains(role($0)) } }

    public func isControl(_ index: Int) -> Bool { Self.pressable.contains(role(index)) || Self.fields.contains(role(index)) }

    public func landing(_ index: Int) -> String {
        let pressed = pressed(index), role = role(pressed), label = label(pressed)
        let isPlain = isWeb(pressed) && (role == "image" || Self.texts.contains(role))
        let name = if !label.isEmpty { "\(role) \(Snapshot.quote(label, Snapshot.maxLabel))" } else if isBlank(pressed) { "a spot with no name" } else { ("aeiou".contains(role.prefix(1)) ? "an " : "a ") + role }
        return "on " + name + (isPlain ? ", which is no link or button" : "")
    }

    private func tellingLabel(_ index: Int) -> String {
        let role = role(index), names = names(index)
        var label = names.first ?? ""
        if Self.fields.contains(role) {
            label = names.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ")
        } else if !Self.texts.contains(role), let telling = names.first(where: { Risk.of(label: $0, nearby: "") != nil && Risk.of(label: $0, nearby: "") != .unclear }) {
            label = telling
        }
        return label
    }

    public func target(_ index: Int) -> ActionContext.Target { target(index, at: nil) }

    public func target(_ index: Int, at spot: CGPoint?) -> ActionContext.Target {
        var target = bareTarget(index)
        (target.nearby, target.further, target.isCut) = surroundings(index, at: spot)
        return target
    }

    private func bareTarget(_ index: Int) -> ActionContext.Target {
        let role = role(index)
        var target = ActionContext.Target(role, tellingLabel(index), isSecure: nodes[index].subrole == "AXSecureTextField", isWeb: isWeb(index))
        if Self.fields.contains(role), !SafetyGate.isPassword(target, evenShown: true) { target.value = nodes[index].value }
        target.isOnlyABox = role == "group" && !hasOwnName(index) && inside(index).contains(where: isControl)
        target.opensPage = isNamedLinkToAPage(index)
        return target
    }

    private func isNamedLinkToAPage(_ index: Int) -> Bool {
        func address(_ index: Int?) -> String? { index.flatMap { nodes[$0].url }.flatMap { Website.isOnTheWeb($0) ? $0.absoluteString.prefix { $0 != "#" }.lowercased() : nil } }
        guard role(index) == "link", let goal = address(index), hasOwnName(index) || !innerText(index).isEmpty else { return false }
        return goal != address(ancestors(index).first { nodes[$0].role == "AXWebArea" })
    }

    private func hasOwnName(_ index: Int) -> Bool {
        let node = nodes[index]
        return [node.title, node.description, node.placeholder, node.help].contains { !Self.withoutIcons($0).allSatisfy(\.isWhitespace) }
    }

    private func surroundings(_ index: Int, at spot: CGPoint?) -> (near: String, far: String, isCut: Bool) {
        let above = ancestors(index)
        if let dialog = above.first(where: { nodes[$0].isDialog }) {
            let (text, isCut) = texts(in: dialog, except: [index])
            return ([nodes[dialog].title, nodes[dialog].description, text].filter { !$0.isEmpty }.joined(separator: " "), "", isCut || !isWhole)
        }
        let frame = nodes[index].frame, isNamed = !label(index).isEmpty
        let groups = isNamed ? above.prefix(6).filter { !isArea($0) } : under(spot ?? CGPoint(x: frame.midX, y: frame.midY), apartFrom: index)
        var near = (text: "", isCut: false), closest = index
        for group in groups {
            let found = texts(in: group, except: [index])
            if found.text.count >= (isNamed ? 12 : 1) { (near, closest) = (found, group); break }
        }
        let far = groups.last.map { $0 == closest ? ("", false) : texts(in: $0, except: [index, closest]) } ?? ("", false)
        return (near.text, far.0, near.isCut || far.1 || !isWhole)
    }

    private func under(_ spot: CGPoint, apartFrom index: Int) -> [Int] {
        func size(_ found: Int) -> CGFloat { nodes[found].frame.width * nodes[found].frame.height }
        let whole = ancestors(index).first(where: isArea) ?? ancestors(index).last ?? index
        return nodes.indices.filter { $0 != index && !isArea($0) && nodes[$0].frame.contains(spot) && size($0) < size(whole) / 2 }
            .sorted { (size($0), -$0) < (size($1), -$1) }.prefix(6).map { $0 }
    }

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

    public func defaultButton(from index: Int?) -> Int? {
        if let defaultButton { return defaultButton }
        guard let index, isWeb(index), submits(index) || isInDialog(index) else { return nil }
        let words = Words.normalized(label(index))
        let isSearch = Self.isSearch(role(index), words)
        let isAlone = isSearch || role(index) == "text area" || !Self.messageWords.isDisjoint(with: words)
        var seen: [Int] = []
        let above = Set(ancestors(index))
        for group in ancestors(index).prefix(8) where nodes[group].role != "AXWindow" {
            let around = inside(group).filter { role($0) == "button" && nodes[$0].isEnabled }
            let buttons = around.filter { !isSearch || !["clear", "reset"].contains(label($0).lowercased()) }
            let risks = buttons.filter { !seen.contains($0) }.map { (button: $0, risk: Risk.of(label: tellingLabel($0), nearby: "")) }
            for risk in Risk.order where risk != .unclear {
                if let found = risks.first(where: { $0.risk == risk }) { return found.button }
            }
            seen = buttons
            if isAlone, !around.isEmpty { break }
        }
        let own = seen.filter { button in !ancestors(button).contains { nodes[$0].role == "AXRow" && !above.contains($0) } }
        return own.count == 1 ? own[0] : nil
    }

    private func submits(_ index: Int) -> Bool { Self.fields.union(["checkbox", "switch", "radio button", "pop-up button"]).contains(role(index)) }

    private func isInDialog(_ index: Int) -> Bool { nodes[index].isDialog || ancestors(index).prefix { !isArea($0) }.contains { nodes[$0].isDialog } }

    private func inside(_ group: Int) -> [Int] {
        var found: [Int] = [], queue = nodes[group].children[...]
        while let next = queue.popFirst() {
            found.append(next)
            queue = nodes[next].children[...] + queue
        }
        return found
    }

    public var addressees: [String] {
        nodes.indices.flatMap { index -> [String] in
            guard Self.fields.contains(role(index)), let first = Words.normalized(label(index)).first, ["to", "cc", "bcc"].contains(first) else { return [] }
            let value = nodes[index].value ?? innerText(index)
            let names = value.split { ",;\n\u{FFFC}".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return value.contains("\u{FFFC}") ? names + [ActionContext.unreadable] : names
        }
    }

    var namedInMessageFields: [String] {
        nodes.indices.filter { Self.fields.contains(role($0)) }.flatMap { Conversation.people(writingIn: bareTarget($0).label) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    static let messageWords: Set<String> = [
        "message", "mensagem", "mensaje", "nachricht", "messaggio", "reply", "prompt", "ask", "chat", "compose", "comment", "body", "anything", "follow", "composer", "answer",
    ]
    private static let otherWords: Set<String> = [
        "search", "find", "filter", "address", "url", "subject", "to", "cc", "bcc", "title", "name", "editor", "terminal", "replace", "rename", "command",
    ]

    public func messageField() -> Int? {
        func score(_ index: Int) -> Int? {
            let node = nodes[index], role = role(index)
            guard ["text area", "text field", "combo box"].contains(role), node.isEnabled, node.frame.width >= 40, node.frame.height >= 10 else { return nil }
            let target = bareTarget(index), first = Words.normalized(target.label), words = Set(first)
            guard !SafetyGate.isPassword(target, evenShown: true), first.first != "terminal" else { return nil }
            if !words.isDisjoint(with: Self.messageWords) { return role == "text area" ? 5 : 4 }
            return words.isDisjoint(with: Self.otherWords) && (first.isEmpty || index == focused) ? 0 : nil
        }
        let found = nodes.indices.compactMap { index in score(index).map { (index: index, score: $0, bottom: nodes[index].frame.maxY) } }
        if let named = found.filter({ $0.score > 0 }).max(by: { ($0.score, $0.bottom) < ($1.score, $1.bottom) }) { return named.index }
        if let focused, found.contains(where: { $0.index == focused }) { return focused }
        return found.count == 1 ? found[0].index : nil
    }

    public func file(_ index: Int) -> URL? {
        if let url = nodes[index].url, url.isFileURL { return url }
        for other in inside(index) + ancestors(index).prefix(3) {
            if let url = nodes[other].url, url.isFileURL { return url }
        }
        return nil
    }

    public func control(_ index: Int, number: Int, map: ScreenMap?, near: String = "") -> Snapshot.Control {
        let frame = nodes[index].frame, spot = frame.isEmpty ? nil : map?.pixel(CGPoint(x: frame.midX, y: frame.midY))
        return Snapshot.Control(number, role(index), label(index), value: shown(index), isEnabled: nodes[index].isEnabled, at: spot.map { .init(x: $0.x, y: $0.y) }, near: near)
    }

    public func textsApart(_ controls: [Int]) -> [Int: String] {
        let alike = Dictionary(grouping: controls) { [role($0), label($0)] }.values.filter { $0.count > 1 }
        return alike.reduce(into: [:]) { found, same in
            let paths = same.map { [$0] + ancestors($0) }
            let holders = paths.joined().reduce(into: [Int: Int]()) { $0[$1, default: 0] += 1 }
            for (index, path) in zip(same, paths) {
                guard let branch = path.prefix(while: { holders[$0] == 1 }).last else { continue }
                var text = branch == index ? "" : texts(in: branch, except: [index]).text
                if text.isEmpty, let siblings = nodes[branch].parent.map({ nodes[$0].children }), let place = siblings.firstIndex(of: branch) {
                    let before = siblings[..<place].reversed().prefix { holders[$0] == nil && !isControl($0) }.reversed()
                    text = before.map { Self.texts.contains(role($0)) ? label($0) : texts(in: $0, except: []).text }.filter { !$0.isEmpty }.joined(separator: " ")
                }
                found[index] = text
            }
        }
    }

    public func controls(matching words: String) -> [Int] {
        let wanted = Words.normalized(words)
        guard !wanted.isEmpty else { return [] }
        return nodes.indices.filter { index in
            let role = role(index)
            guard Self.pressable.contains(role) || Self.fields.contains(role) || ["row", "cell", "image", Snapshot.page].contains(role) && !label(index).isEmpty else { return false }
            return Self.matches(wanted, [label(index), shown(index) ?? "", role == "search field" ? role : ""])
        }
    }

    public static func matches(_ wanted: [String], _ parts: [String]) -> Bool {
        let words = Words.normalized(parts.joined(separator: " "))
        return wanted.allSatisfy { part in words.contains { $0.hasPrefix(part) } }
    }

    public func snapshot(app: String, window: String, area: CGRect, map: ScreenMap? = nil) -> (snapshot: Snapshot, order: [Int]) {
        let top = nodes.indices.last { nodes[$0].role == "AXSheet" }
        var strong: [Int] = [], weak: [Int] = [], places: [Int: Int] = [:], text = Hasher()
        var queue = top.map { [$0] } ?? nodes.indices.filter { nodes[$0].parent == nil }.reversed()
        while let next = queue.popLast() {
            let role = role(next), frame = nodes[next].frame
            places[next] = places.count
            if next == focused || frame.width >= 4 && frame.height >= 4 && frame.intersects(area) {
                let value = Self.movesAlone.contains(nodes[next].role) ? "" : nodes[next].value ?? ""
                for part in [nodes[next].title, nodes[next].description, value] where !part.isEmpty { text.combine(part) }
                if Self.pressable.contains(role) || Self.fields.contains(role) {
                    let isName = role == "text field" && next != focused && ancestors(next).prefix(3).contains { self.role($0) == "row" }
                    if !isName { strong.append(next) }
                } else if ["row", "cell", "image"].contains(role), !label(next).isEmpty, !isInside(next, weak.last) {
                    weak.append(next)
                }
            }
            if !Self.pressable.contains(role) { queue += nodes[next].children.reversed() }
        }
        let page = top == nil ? nodes.firstIndex { $0.role == "AXWebArea" } : nil, room = Snapshot.maxControls - (page == nil ? 0 : 1)
        let onPage = strong.filter(isWeb), around = strong.filter { !isWeb($0) }
        let pageRoom = max(room - around.count, min(onPage.count, room / 2))
        var chosen = Array(around.prefix(room - min(pageRoom, onPage.count)) + onPage.prefix(pageRoom))
        chosen += weak.prefix(room - chosen.count)
        if let focused, strong.contains(focused), !chosen.contains(focused) { chosen[chosen.count - 1] = focused }
        chosen.sort { places[$0]! < places[$1]! }
        if let page { chosen.append(page) }
        let controls = chosen.enumerated().map { control($1, number: $0 + 1, map: map) }
        let number = focused.flatMap(chosen.firstIndex(of:)).map { $0 + 1 }
        var snapshot = Snapshot(app: app, window: window, focused: number, controls: controls)
        snapshot.unlisted = strong.count + weak.count - chosen.count + (page == nil ? 0 : 1)
        snapshot.isPartial = !isWhole
        snapshot.textDigest = text.finalize()
        return (snapshot, chosen)
    }

    private func isInside(_ index: Int, _ other: Int?) -> Bool { other.map(ancestors(index).contains) ?? false }

    public func control(at point: CGPoint, inside index: Int) -> Int? {
        guard !isWeb(index) else { return nil }
        let area = nodes[index].frame, isEmpty = nodes[index].children.isEmpty
        return nodes.indices.filter { found in
            isControl(found) && !label(found).isEmpty && nodes[found].frame.contains(point) && area.contains(nodes[found].frame)
                && (isEmpty || isInside(found, index))
        }.min { nodes[$0].frame.width * nodes[$0].frame.height < nodes[$1].frame.width * nodes[$1].frame.height }
    }

    private func shown(_ index: Int) -> String? {
        switch role(index) {
        case "checkbox", "switch", "radio button", "tab": nodes[index].value.flatMap { ["1": "on", "0": "off", "2": "mixed"][$0] }
        case "pop-up button", "slider", "stepper": nodes[index].value
        default: bareTarget(index).value
        }
    }
}
