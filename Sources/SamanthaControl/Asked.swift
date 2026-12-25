import AppKit
import SamanthaCore

struct Asked: Sendable {
    struct Button: Equatable, Sendable { let label: String, frame: CGRect, isEnabled: Bool, isBeforeTheAddress: Bool }

    let buttons: [Button], pointer: CGPoint, typed: String?
}

extension Computer {
    func asked(_ aim: Aim) async -> Asked? {
        guard aim.app.isBrowser, let part = aim.context.target ?? aim.context.focus, part.isWeb else { return nil }
        let asks = switch aim.action {
        case .press(_, let kind), .click(_, _, let kind): kind != .right && part.role == "button"
        case .key(let combo): ["return", "enter"].contains(combo.key) && (part.isText || part.role == "button")
        default: false
        }
        return asks ? Asked(buttons: buttons(of: aim.app), pointer: await Desktop.pointer, typed: part.value) : nil
    }

    func isLoading(_ browser: App, since asked: Asked, from before: Shade, to shade: Shade) -> Bool {
        let now = buttons(of: browser), names = Set(now.map(\.label)), old = Set(asked.buttons.map(\.label))
        if !names.isSubset(of: old), !names.isSuperset(of: old) { return true }
        return asked.buttons.contains {
            $0.isBeforeTheAddress && now.contains($0) && !$0.frame.contains(asked.pointer) && shade.looksDifferent(from: before, at: $0.frame)
        }
    }

    private func buttons(of browser: App) -> [Asked.Button] {
        let parts = window(of: browser)?.outsidePages ?? [], address = parts.first { [kAXTextFieldRole, kAXComboBoxRole].contains($0.role) }?.frame ?? .null
        return parts.filter { $0.role == kAXButtonRole }.map { button in
            let frame = button.frame ?? .null, isInItsRow = (address.minY...max(address.minY, address.maxY)).contains(frame.midY)
            return .init(label: button.label, frame: frame, isEnabled: button.bool(kAXEnabledAttribute) != false, isBeforeTheAddress: isInItsRow && frame.maxX <= address.minX)
        }
    }
}
