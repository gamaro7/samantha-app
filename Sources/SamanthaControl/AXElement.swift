import ApplicationServices
import Foundation

public struct AXElement: @unchecked Sendable, Hashable {
    public let raw: AXUIElement

    public init(_ raw: AXUIElement) { self.raw = raw }

    static let system: AXElement = {
        let element = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(element, 0.25)
        return AXElement(element)
    }()

    public static func app(_ pid: pid_t) -> AXElement {
        _ = system
        return AXElement(AXUIElementCreateApplication(pid))
    }

    var pid: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(raw, &pid) == .success ? pid : nil
    }

    private var mayBeHers: Bool { pid.map { $0 == getpid() } ?? true }

    private func answer<T>(_ ask: () -> T) -> T {
        guard !Thread.isMainThread, mayBeHers else { return ask() }
        return DispatchQueue.main.sync(execute: ask)
    }

    public static func == (a: AXElement, b: AXElement) -> Bool { CFEqual(a.raw, b.raw) }
    public func hash(into hasher: inout Hasher) { hasher.combine(CFHash(raw)) }

    public func value(_ attribute: String) -> CFTypeRef? {
        answer {
            var result: CFTypeRef?
            return AXUIElementCopyAttributeValue(raw, attribute as CFString, &result) == .success ? result : nil
        }
    }

    var answers: Bool {
        answer {
            var result: CFTypeRef?
            return AXUIElementCopyAttributeValue(raw, kAXRoleAttribute as CFString, &result) != .cannotComplete
        }
    }

    func string(_ attribute: String) -> String? { value(attribute) as? String }
    public func bool(_ attribute: String) -> Bool? { value(attribute) as? Bool }

    public func element(_ attribute: String) -> AXElement? {
        guard let value = value(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return AXElement(value as! AXUIElement)
    }

    public func elements(_ attribute: String) -> [AXElement] {
        (value(attribute) as? [AXUIElement] ?? []).map(AXElement.init)
    }

    public func values(_ attributes: [String]) -> [String: CFTypeRef] { read(attributes)?.found ?? [:] }

    func answeredValues(_ attributes: [String]) -> [String: CFTypeRef]? {
        guard let (found, isWhole) = read(attributes), isWhole else { return nil }
        return found
    }

    private func read(_ attributes: [String]) -> (found: [String: CFTypeRef], isWhole: Bool)? {
        var result: CFArray?
        guard answer({ AXUIElementCopyMultipleAttributeValues(raw, attributes as CFArray, [], &result) }) == .success, let list = result as? [CFTypeRef],
            list.count == attributes.count
        else { return nil }
        var found: [String: CFTypeRef] = [:], isWhole = true
        for (attribute, value) in zip(attributes, list) {
            guard CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetType(value as! AXValue) == .axError else {
                found[attribute] = value
                continue
            }
            var error = AXError.success
            AXValueGetValue(value as! AXValue, .axError, &error)
            if error != .attributeUnsupported, error != .noValue { isWhole = false }
        }
        return (found, isWhole)
    }

    public func element(at point: CGPoint) -> AXElement? {
        var found: AXUIElement?
        return answer { AXUIElementCopyElementAtPosition(raw, Float(point.x), Float(point.y), &found) } == .success ? found.map(AXElement.init) : nil
    }

    var parent: AXElement? { element(kAXParentAttribute) }

    public func exactElement(at point: CGPoint) async throws -> AXElement? {
        guard let answer = try await Self.settled(ask: { element(at: point) }, needed: { $0.answersNeeded(at: point) }) else { return nil }
        guard answer.isPlain, let control = answer.contents(at: point).control else { return answer }
        let chain = Reading.chain(answer)
        return chain.index(of: answer).map { chain.tree.isControl(chain.tree.pressed($0)) } == true ? answer : control
    }

    static func settled<Answer: Equatable>(
        within limit: Duration = .seconds(5), every pause: Duration = .milliseconds(15), ask: () -> Answer?, needed: (Answer) -> Int
    ) async throws -> Answer? {
        let end = ContinuousClock.now + limit
        var answer = ask(), times = 1, enough = sure
        while times < enough {
            try await Task.sleep(for: pause)
            let next = ask()
            if next != answer, .now >= end { return nil }
            (answer, times, enough) = next == answer ? (answer, times + 1, enough) : (next, 1, sure)
            if times == sure, enough == sure { enough = answer.map(needed) ?? sure }
        }
        return answer
    }

    private static let sure = 4, unsure = 16, doubtful = 100

    private func answersNeeded(at point: CGPoint) -> Int {
        guard isPlain else { return Self.sure }
        let (control, isEmpty) = contents(at: point)
        return control != nil ? Self.doubtful : isEmpty ? Self.sure : Self.unsure
    }

    private var isPlain: Bool { [kAXGroupRole, kAXScrollAreaRole, "AXWebArea"].contains(role) }

    private func contents(at point: CGPoint) -> (control: AXElement?, isEmpty: Bool) {
        var isEmpty = true, inside = [self]
        while let next = inside.popLast() {
            for child in next.children where child.frame?.contains(point) == true {
                if Reading.isControl(child) { return (child, false) }
                isEmpty = false
                inside.append(child)
            }
        }
        return (nil, isEmpty)
    }

    public var role: String { string(kAXRoleAttribute) ?? "" }
    public var subrole: String { string(kAXSubroleAttribute) ?? "" }
    var children: [AXElement] { elements(kAXChildrenAttribute) }
    public var text: String? { string(kAXValueAttribute) }

    func value(_ attribute: String, for given: CFTypeRef) -> CFTypeRef? {
        answer {
            var result: CFTypeRef?
            return AXUIElementCopyParameterizedAttributeValue(raw, attribute as CFString, given, &result) == .success ? result : nil
        }
    }

    var visibleText: String? {
        guard let range = value(kAXVisibleCharacterRangeAttribute), let text = value(kAXStringForRangeParameterizedAttribute, for: range) else {
            return self.text.map { String($0.suffix(10_000)) }
        }
        return text as? String
    }

    var window: AXElement? { element(kAXWindowAttribute) }

    private static let names = [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute]

    public var label: String {
        for attribute in Self.names { if let text = string(attribute), !text.isEmpty { return text } }
        return ""
    }

    var item: (title: String, isEnabled: Bool) {
        let found = values(Self.names + [kAXEnabledAttribute])
        return (Self.names.lazy.compactMap { found[$0] as? String }.first { !$0.isEmpty } ?? "", found[kAXEnabledAttribute] as? Bool ?? true)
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
        return answer { AXUIElementIsAttributeSettable(raw, attribute as CFString, &settable) } == .success && settable.boolValue
    }

    @discardableResult
    public func set(_ attribute: String, _ value: CFTypeRef) -> AXError {
        answer { AXUIElementSetAttributeValue(raw, attribute as CFString, value) }
    }

    private static let fullScreen = "AXFullScreen"
    var fillsScreen: Bool { bool(Self.fullScreen) == true }

    @discardableResult
    public func fillScreen(_ isOn: Bool) -> AXError { set(Self.fullScreen, isOn ? kCFBooleanTrue : kCFBooleanFalse) }

    @discardableResult
    func move(to origin: CGPoint) -> AXError {
        var origin = origin
        return set(kAXPositionAttribute, AXValueCreate(.cgPoint, &origin)!)
    }

    @discardableResult
    func resize(to size: CGSize) -> AXError {
        var size = size
        return set(kAXSizeAttribute, AXValueCreate(.cgSize, &size)!)
    }

    @discardableResult
    public func perform(_ action: String) -> AXError { answer { AXUIElementPerformAction(raw, action as CFString) } }

    func can(_ action: String) -> Bool {
        var names: CFArray?
        return answer { AXUIElementCopyActionNames(raw, &names) } == .success && (names as? [String])?.contains(action) == true
    }

    private var answeredChildren: [AXElement]? {
        answer {
            var result: CFTypeRef?
            let error = AXUIElementCopyAttributeValue(raw, kAXChildrenAttribute as CFString, &result)
            return error == .cannotComplete ? nil : (result as? [AXUIElement] ?? []).map(AXElement.init)
        }
    }

    public func firstDescendant(where matches: (AXElement) -> Bool) -> AXElement? {
        var queue = children[...]
        while let next = queue.popFirst(), !Task.isCancelled {
            if matches(next) { return next }
            guard let below = next.answeredChildren else { return nil }
            queue += below.filter { $0 != next }
        }
        return nil
    }

    public func descendants() -> [AXElement] {
        var found: [AXElement] = []
        _ = firstDescendant { found.append($0); return false }
        return found
    }
}
