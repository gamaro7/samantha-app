import ApplicationServices
import Carbon.HIToolbox
import SamanthaCore

extension Computer {
    private static let deleteKeys: [String: (code: Int, glyph: Int, characters: Set<String>)] = [
        "delete": (kVK_Delete, kMenuDeleteLeftGlyph, ["\u{8}", "\u{7F}"]),
        "forwarddelete": (kVK_ForwardDelete, kMenuDeleteRightGlyph, ["\u{F728}"]),
    ]

    static func takes(_ combo: KeyCombo, code: Int?, glyph: Int?, character: String?, modifiers: Int?) -> Bool {
        guard let key = deleteKeys[combo.key] else { return false }
        let held = combo.modifiers
        let wanted = (held.contains(.cmd) ? 0 : kMenuNoCommandModifier) | (held.contains(.shift) ? kMenuShiftModifier : 0)
            | (held.contains(.opt) ? kMenuOptionModifier : 0) | (held.contains(.ctrl) ? kMenuControlModifier : 0)
        let isKey = code == key.code || glyph == key.glyph || character.map(key.characters.contains) == true
        return isKey && modifiers ?? 0 == wanted
    }

    static func keyMenu(_ combo: KeyCombo, in app: App) -> ActionContext.KeyMenu {
        guard deleteKeys[combo.key] != nil else { return .none }
        guard let bar = app.element.element(kAXMenuBarAttribute), let top = items(of: bar), !top.isEmpty else { return .unread }
        let attributes = [kAXTitleAttribute, kAXChildrenAttribute, kAXMenuItemCmdVirtualKeyAttribute, kAXMenuItemCmdGlyphAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdModifiersAttribute]
        let deadline = ContinuousClock.now + .seconds(2)
        var waiting = top.reversed().map { (item: $0, path: [String]()) }, read = 0
        while let (item, path) = waiting.popLast() {
            read += 1
            guard read <= 5_000, ContinuousClock.now < deadline, let found = item.answeredValues(attributes) else { return .unread }
            let title = found[kAXTitleAttribute] as? String ?? ""
            let code = found[kAXMenuItemCmdVirtualKeyAttribute] as? Int, glyph = found[kAXMenuItemCmdGlyphAttribute] as? Int
            if takes(combo, code: code, glyph: glyph, character: found[kAXMenuItemCmdCharAttribute] as? String, modifiers: found[kAXMenuItemCmdModifiersAttribute] as? Int) {
                return .item(path + [title])
            }
            guard let menu = (found[kAXChildrenAttribute] as? [AXUIElement])?.first.map(AXElement.init) else {
                if path.isEmpty { return .unread }
                continue
            }
            guard let inside = items(of: menu), !path.isEmpty || !inside.isEmpty else { return .unread }
            waiting += inside.reversed().map { ($0, path + [title]) }
        }
        return .none
    }

    private static func items(of element: AXElement) -> [AXElement]? {
        element.answeredValues([kAXChildrenAttribute]).map { ($0[kAXChildrenAttribute] as? [AXUIElement] ?? []).map(AXElement.init) }
    }

    package func keyMenuInFront(_ combo: KeyCombo) async -> ActionContext.KeyMenu {
        guard let app = await Desktop.front else { return .unread }
        return Self.keyMenu(combo, in: app)
    }
}
