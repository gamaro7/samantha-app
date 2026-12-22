import Carbon.HIToolbox
import SamanthaCore

package struct Keyboard: Sendable {
    private let characters: [String: (code: CGKeyCode, needsShift: Bool)], withCommand: [String: CGKeyCode]

    private static let named: [String: Int] = [
        "return": kVK_Return, "enter": kVK_ANSI_KeypadEnter, "tab": kVK_Tab, "space": kVK_Space, "esc": kVK_Escape, "delete": kVK_Delete,
        "forwarddelete": kVK_ForwardDelete, "up": kVK_UpArrow, "down": kVK_DownArrow, "left": kVK_LeftArrow, "right": kVK_RightArrow,
        "home": kVK_Home, "end": kVK_End, "pageup": kVK_PageUp, "pagedown": kVK_PageDown, "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4,
        "f5": kVK_F5, "f6": kVK_F6, "f7": kVK_F7, "f8": kVK_F8, "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12,
    ]

    @MainActor
    package static func current() -> Keyboard? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        return Keyboard(layout: Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data)
    }

    init(layout data: Data) {
        var characters: [String: (CGKeyCode, Bool)] = [:], withCommand: [String: CGKeyCode] = [:]
        data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return }
            for held in [0, shiftKey, cmdKey] {
                for code in 0..<UInt16(51) where code != UInt16(kVK_Return) && code != UInt16(kVK_Tab) && code != UInt16(kVK_Space) {
                    var dead: UInt32 = 0, length = 0, buffer = [UniChar](repeating: 0, count: 4)
                    let status = UCKeyTranslate(
                        layout, code, UInt16(kUCKeyActionDown), UInt32(held >> 8), UInt32(LMGetKbdType()),
                        OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, buffer.count, &length, &buffer)
                    guard status == noErr, length > 0 else { continue }
                    let character = String(utf16CodeUnits: buffer, count: length)
                    if held == cmdKey {
                        if withCommand[character] == nil { withCommand[character] = code }
                    } else if characters[character] == nil {
                        characters[character] = (code, held == shiftKey)
                    }
                }
            }
        }
        (self.characters, self.withCommand) = (characters, withCommand)
    }

    package func key(_ combo: KeyCombo) -> (code: CGKeyCode, flags: CGEventFlags)? {
        var flags: CGEventFlags = []
        for modifier in combo.modifiers {
            switch modifier {
            case .cmd: flags.insert(.maskCommand)
            case .shift: flags.insert(.maskShift)
            case .opt: flags.insert(.maskAlternate)
            case .ctrl: flags.insert(.maskControl)
            }
        }
        if let code = Self.named[combo.key] { return (CGKeyCode(code), flags) }
        if combo.modifiers.contains(.cmd), let code = withCommand[combo.key] { return (code, flags) }
        guard let found = characters[combo.key] else { return nil }
        if found.needsShift { flags.insert(.maskShift) }
        return (found.code, flags)
    }
}
