import AppKit
import SamanthaCore

struct Asked: Sendable {
    struct Button: Equatable, Sendable {
        let label: String, frame: CGRect, isEnabled: Bool, isBeforeTheAddress: Bool
        var name: String { label.filter { !$0.isNumber } }
        func isInPlace(of other: Button) -> Bool { hypot(frame.midX - other.frame.midX, frame.midY - other.frame.midY) < 4 }
    }

    let page: URL, buttons: [Button], pointer: CGPoint

    func isLoading(_ now: [Button], looksDifferent: (CGRect) -> Bool) -> Bool {
        buttons.contains { old in
            guard let button = now.first(where: old.isInPlace) else { return false }
            return button.name != old.name || old.isBeforeTheAddress && button.isEnabled == old.isEnabled && !old.frame.contains(pointer) && looksDifferent(old.frame)
        }
    }
}

extension Tab {
    var shownButtons: [Asked.Button] {
        let address = bar?.frame ?? .null
        return buttons.map { button in
            let frame = button.frame ?? .null, isInItsRow = (address.minY...max(address.minY, address.maxY)).contains(frame.midY)
            return .init(label: button.label, frame: frame, isEnabled: button.bool(kAXEnabledAttribute) != false, isBeforeTheAddress: isInItsRow && frame.maxX <= address.minX)
        }
    }
}

extension Computer {
    func asked(_ aim: Aim) async -> Asked? {
        guard aim.app.isBrowser, let part = aim.context.target ?? aim.context.focus, part.isWeb else { return nil }
        let asks = switch aim.action {
        case .press(_, let kind), .click(_, _, let kind): kind != .right && part.role == "button"
        case .key(let combo): ["return", "enter"].contains(combo.key) && (part.isText || part.role == "button")
        default: false
        }
        guard asks, let tab = window(of: aim.app)?.tab, let page = tab.page else { return nil }
        return Asked(page: page, buttons: tab.area?.isStillLoading == true ? [] : tab.shownButtons, pointer: await Desktop.pointer)
    }
}
