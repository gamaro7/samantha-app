import ApplicationServices
import Foundation
import SamanthaCore

/// Part of an app's window at one moment: what it says, and the real elements behind it.
struct Reading: Sendable {
    private(set) var tree = ScreenTree()
    private(set) var elements: [AXElement] = []
    private var indexes: [AXElement: Int] = [:]
    /// False when time ran out or the window holds too much.
    var isWhole: Bool { tree.isWhole }
    /// The window it is in, which isn't always the one in front.
    var window: AXElement? { tree.nodes.firstIndex { $0.role == kAXWindowRole }.map { elements[$0] } }

    func index(of element: AXElement) -> Int? { indexes[element] }

    private mutating func add(_ element: AXElement, _ node: ScreenTree.Node, to parent: Int?) -> Int {
        let index = tree.add(node, to: parent)
        elements.append(element)
        indexes[element] = index
        return index
    }

    private mutating func find(_ focus: AXElement?, _ button: AXElement?) {
        tree.focused = focus.flatMap { indexes[$0] }
        // It may be outside the part that was read.
        tree.defaultButton = button.map { indexes[$0] ?? add($0, Self.node($0), to: elements.isEmpty ? nil : 0) }
    }

    // MARK: - Reading

    /// A whole window, top down, so that running out of time leaves out details and not a whole side.
    static func window(_ window: AXElement, focus: AXElement?, limit: Int = 3_000, within: Duration = .milliseconds(700)) -> Reading {
        var reading = Reading()
        reading.fill(from: window, below: nil, limit: limit, until: .now + within)
        reading.find(focus, window.element(kAXDefaultButtonAttribute))
        return reading
    }

    /// One element, everything it is in, and what surrounds it: enough to judge a press. Much quicker than a window.
    static func around(_ element: AXElement, focus: AXElement? = nil) -> Reading {
        var above: [AXElement] = [], next = element.parent
        while let parent = next, above.count < 60 {
            above.append(parent)
            next = parent.role == kAXWindowRole ? nil : parent.parent
        }
        let nodes = above.map(node)
        // The whole dialog, or a few levels up, but never a whole page or window.
        let edge = nodes.firstIndex { ["AXWindow", "AXWebArea", "AXApplication"].contains($0.role) } ?? nodes.count
        let dialog = nodes[..<edge].firstIndex(where: \.isDialog)
            // A dialog can also be a window of its own.
            ?? (edge < nodes.count && nodes[edge].isDialog ? edge : nil)
        let root = dialog ?? min(5, edge - 1)

        var reading = Reading(), parent: Int?
        for level in above.indices.reversed() where level > root { parent = reading.add(above[level], nodes[level], to: parent) }
        reading.fill(from: root >= 0 ? above[root] : element, below: parent, limit: 600, until: .now + .milliseconds(200))
        if reading.indexes[element] == nil {
            // It wasn't reached in time, or its parent doesn't list it.
            parent = root >= 0 ? reading.indexes[above[root]] : parent
            for level in above.indices.reversed() where level < root { parent = reading.indexes[above[level]] ?? reading.add(above[level], nodes[level], to: parent) }
            _ = reading.add(element, node(element), to: parent)
            reading.tree.isWhole = false
        }
        // A sheet has one of its own.
        let button = zip(above, nodes).lazy.filter { $0.1.role == kAXWindowRole || $0.1.isDialog }.compactMap { $0.0.element(kAXDefaultButtonAttribute) }.first
        reading.find(focus ?? element, button)
        return reading
    }

    /// One element and what it is in, without its surroundings. Takes a few milliseconds.
    static func chain(_ element: AXElement) -> Reading {
        var chain = [(element, node(element))]
        while chain.last!.1.role != kAXWindowRole, chain.count < 60, let parent = chain.last!.0.parent { chain.append((parent, node(parent))) }
        var reading = Reading(), parent: Int?
        for (element, node) in chain.reversed() { parent = reading.add(element, node, to: parent) }
        reading.tree.focused = parent
        return reading
    }

    private mutating func fill(from root: AXElement, below parent: Int?, limit: Int, until deadline: ContinuousClock.Instant) {
        var queue = [(element: root, parent: parent)], next = 0
        while next < queue.count {
            guard elements.count < limit, ContinuousClock.now < deadline, !Task.isCancelled else { tree.isWhole = false; return }
            let (element, parent) = queue[next]
            next += 1
            // Some apps list an element twice, or inside itself.
            guard indexes[element] == nil else { continue }
            let index = add(element, Self.node(element), to: parent)
            queue += Self.children(of: element, tree.nodes[index].role).map { ($0, index) }
        }
    }

    /// Only what is in view, for lists that can hold thousands.
    private static func children(of element: AXElement, _ role: String) -> [AXElement] {
        switch role {
        case kAXTableRole, kAXOutlineRole:
            let rows = element.elements(kAXVisibleRowsAttribute)
            if !rows.isEmpty { return rows }
        case kAXListRole, kAXBrowserRole:
            let items = element.elements(kAXVisibleChildrenAttribute)
            if !items.isEmpty { return items }
        default: break
        }
        return element.children
    }

    private static let attributes = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute, kAXPositionAttribute,
        kAXSizeAttribute, kAXEnabledAttribute, kAXURLAttribute,
    ]
    private static let valued: Set<String> = [
        kAXStaticTextRole, "AXHeading", kAXTextFieldRole, kAXComboBoxRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXPopUpButtonRole, kAXSliderRole,
        kAXIncrementorRole, kAXTextAreaRole,
    ]

    static func node(_ element: AXElement) -> ScreenTree.Node {
        let values = element.values(attributes)
        func text(_ name: String) -> String { values[name] as? String ?? "" }
        var node = ScreenTree.Node(
            text(kAXRoleAttribute), subrole: text(kAXSubroleAttribute), title: text(kAXTitleAttribute), description: text(kAXDescriptionAttribute),
            placeholder: text("AXPlaceholderValue"), help: text(kAXHelpAttribute), isEnabled: values[kAXEnabledAttribute] as? Bool ?? true,
            url: values[kAXURLAttribute] as? URL)
        if let position = values[kAXPositionAttribute], let size = values[kAXSizeAttribute] { node.frame = AXElement.frame(position, size) ?? .zero }
        guard valued.contains(node.role) else { return node }
        // A password isn't even read.
        if node.subrole != kAXSecureTextFieldSubrole, node.role != kAXTextAreaRole || (element.value(kAXNumberOfCharactersAttribute) as? Int ?? .max) <= 4_000 {
            let value = element.value(kAXValueAttribute)
            node.value = value as? String ?? (value as? NSNumber)?.stringValue
        }
        // Its name can be a text next to it.
        if node.role != kAXStaticTextRole, node.title.isEmpty, node.description.isEmpty, let title = element.element(kAXTitleUIElementAttribute) {
            node.title = title.text ?? title.label
        }
        return node
    }
}
