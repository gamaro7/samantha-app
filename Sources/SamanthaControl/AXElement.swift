import ApplicationServices
import Foundation

/// One thing on screen, as macOS accessibility describes it.
public struct AXElement: @unchecked Sendable, Equatable {
    public let raw: AXUIElement

    public init(_ raw: AXUIElement) { self.raw = raw }

    public static func app(_ pid: pid_t) -> AXElement {
        let element = AXUIElementCreateApplication(pid)
        // A frozen app must not freeze Samantha.
        AXUIElementSetMessagingTimeout(element, 0.25)
        return AXElement(element)
    }

    public static func == (a: AXElement, b: AXElement) -> Bool { CFEqual(a.raw, b.raw) }

    // MARK: - Reading

    public func value(_ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(raw, attribute as CFString, &result) == .success ? result : nil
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

    public var role: String { string(kAXRoleAttribute) ?? "" }
    public var subrole: String { string(kAXSubroleAttribute) ?? "" }
    public var children: [AXElement] { elements(kAXChildrenAttribute) }
    public var text: String? { string(kAXValueAttribute) }

    /// The first name an app gives for this, whichever attribute it uses.
    public var label: String {
        for attribute in [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute] {
            if let text = string(attribute), !text.isEmpty { return text }
        }
        return ""
    }

    public var isSecure: Bool { subrole == kAXSecureTextFieldSubrole }

    public var frame: CGRect? {
        guard let position = value(kAXPositionAttribute), let size = value(kAXSizeAttribute),
            CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &rect.origin), AXValueGetValue(size as! AXValue, .cgSize, &rect.size)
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
}
