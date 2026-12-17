import ApplicationServices
import Foundation

/// One thing on screen, as macOS accessibility describes it.
public struct AXElement: @unchecked Sendable, Hashable {
    public let raw: AXUIElement

    public init(_ raw: AXUIElement) { self.raw = raw }

    /// The whole Mac. A frozen app must not freeze Samantha, and a time limit set here counts for every app.
    static let system: AXElement = {
        let element = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(element, 0.25)
        return AXElement(element)
    }()

    public static func app(_ pid: pid_t) -> AXElement {
        _ = system
        return AXElement(AXUIElementCreateApplication(pid))
    }

    /// The process it belongs to.
    public var pid: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(raw, &pid) == .success ? pid : nil
    }

    public static func == (a: AXElement, b: AXElement) -> Bool { CFEqual(a.raw, b.raw) }
    public func hash(into hasher: inout Hasher) { hasher.combine(CFHash(raw)) }

    // MARK: - Reading

    public func value(_ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(raw, attribute as CFString, &result) == .success ? result : nil
    }

    /// False when the app took too long to answer.
    var answers: Bool {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(raw, kAXRoleAttribute as CFString, &result) != .cannotComplete
    }

    public func string(_ attribute: String) -> String? { value(attribute) as? String }
    public func bool(_ attribute: String) -> Bool? { value(attribute) as? Bool }

    public func element(_ attribute: String) -> AXElement? {
        guard let value = value(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return AXElement(value as! AXUIElement)
    }

    public func elements(_ attribute: String) -> [AXElement] {
        (value(attribute) as? [AXUIElement] ?? []).map(AXElement.init)
    }

    /// Several at once, which is much faster than one by one. Those the app doesn't have are missing.
    public func values(_ attributes: [String]) -> [String: CFTypeRef] {
        var result: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(raw, attributes as CFArray, [], &result) == .success, let list = result as? [CFTypeRef],
            list.count == attributes.count
        else { return [:] }
        return Dictionary(uniqueKeysWithValues: zip(attributes, list).filter { _, value in
            CFGetTypeID(value) != AXValueGetTypeID() || AXValueGetType(value as! AXValue) != .axError
        })
    }

    /// Whatever of this app is at a point of the screen.
    public func element(at point: CGPoint) -> AXElement? {
        var found: AXUIElement?
        return AXUIElementCopyElementAtPosition(raw, Float(point.x), Float(point.y), &found) == .success ? found.map(AXElement.init) : nil
    }

    public var parent: AXElement? { element(kAXParentAttribute) }

    public var role: String { string(kAXRoleAttribute) ?? "" }
    public var subrole: String { string(kAXSubroleAttribute) ?? "" }
    public var children: [AXElement] { elements(kAXChildrenAttribute) }
    public var text: String? { string(kAXValueAttribute) }

    /// Only what can be seen now. A terminal's whole text is everything it ever showed.
    var visibleText: String? {
        var text: CFTypeRef?
        guard let range = value(kAXVisibleCharacterRangeAttribute),
            AXUIElementCopyParameterizedAttributeValue(raw, kAXStringForRangeParameterizedAttribute as CFString, range, &text) == .success
        else { return self.text.map { String($0.suffix(10_000)) } }
        return text as? String
    }

    var window: AXElement? { element(kAXWindowAttribute) }

    /// The first name an app gives for this, whichever attribute it uses.
    public var label: String {
        for attribute in [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute] {
            if let text = string(attribute), !text.isEmpty { return text }
        }
        return ""
    }

    public var isSecure: Bool { subrole == kAXSecureTextFieldSubrole }

    public var frame: CGRect? {
        guard let position = value(kAXPositionAttribute), let size = value(kAXSizeAttribute) else { return nil }
        return Self.frame(position, size)
    }

    static func frame(_ position: CFTypeRef, _ size: CFTypeRef) -> CGRect? {
        var rect = CGRect.zero
        guard CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID(),
            AXValueGetValue(position as! AXValue, .cgPoint, &rect.origin), AXValueGetValue(size as! AXValue, .cgSize, &rect.size)
        else { return nil }
        return rect
    }

    public func canSet(_ attribute: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(raw, attribute as CFString, &settable) == .success && settable.boolValue
    }

    // MARK: - Changing

    @discardableResult
    public func set(_ attribute: String, _ value: CFTypeRef) -> AXError {
        AXUIElementSetAttributeValue(raw, attribute as CFString, value)
    }

    @discardableResult
    public func perform(_ action: String) -> AXError { AXUIElementPerformAction(raw, action as CFString) }

    public func can(_ action: String) -> Bool {
        var names: CFArray?
        return AXUIElementCopyActionNames(raw, &names) == .success && (names as? [String])?.contains(action) == true
    }

    // MARK: - Searching

    /// Everything inside, nearest first, up to `limit` elements or the deadline.
    public func descendants(limit: Int = 5_000, within: Duration = .seconds(3)) -> [AXElement] {
        let deadline = ContinuousClock.now + within
        var found: [AXElement] = []
        var queue = children[...]
        while let next = queue.popFirst(), found.count < limit, ContinuousClock.now < deadline {
            found.append(next)
            queue += next.children
        }
        return found
    }
}

extension AXElement {
    /// Chrome and Electron apps show no controls until something asks for them.
    public func wakeAccessibility() {
        set("AXManualAccessibility", kCFBooleanTrue)
        if value("AXManualAccessibility") == nil { set("AXEnhancedUserInterface", kCFBooleanTrue) }
    }

    /// The address of the page in this window.
    var firstPage: URL? {
        descendants(limit: 400, within: .milliseconds(150)).first { $0.role == "AXWebArea" }?.value(kAXURLAttribute) as? URL
    }
}
