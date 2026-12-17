import Carbon.HIToolbox
import SamanthaCore

/// Which key makes which character on the user's own keyboard layout.
struct Keyboard: Sendable {
    private let characters: [String: (code: CGKeyCode, needsShift: Bool)]

    private static let named: [String: Int] = [
        "return": kVK_Return, "enter": kVK_ANSI_KeypadEnter, "tab": kVK_Tab, "space": kVK_Space, "esc": kVK_Escape, "delete": kVK_Delete,
        "forwarddelete": kVK_ForwardDelete, "up": kVK_UpArrow, "down": kVK_DownArrow, "left": kVK_LeftArrow, "right": kVK_RightArrow,
        "home": kVK_Home, "end": kVK_End, "pageup": kVK_PageUp, "pagedown": kVK_PageDown, "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4,
        "f5": kVK_F5, "f6": kVK_F6, "f7": kVK_F7, "f8": kVK_F8, "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12,
    ]

    /// macOS only answers this on the main thread.
    @MainActor
    static func current() -> Keyboard? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var characters: [String: (CGKeyCode, Bool)] = [:]
        data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return }
            // Keys without Shift come first, so "1" is never typed as Shift and something else.
            for needsShift in [false, true] {
                // The keys above 49 are the keypad and the named keys.
                for code in 0..<UInt16(51) where code != UInt16(kVK_Return) && code != UInt16(kVK_Tab) && code != UInt16(kVK_Space) {
                    var dead: UInt32 = 0, length = 0, buffer = [UniChar](repeating: 0, count: 4)
                    let status = UCKeyTranslate(
                        layout, code, UInt16(kUCKeyActionDown), needsShift ? UInt32(shiftKey >> 8) : 0, UInt32(LMGetKbdType()),
                        OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, buffer.count, &length, &buffer)
                    guard status == noErr, length > 0 else { continue }
                    let character = String(utf16CodeUnits: buffer, count: length)
                    if characters[character] == nil { characters[character] = (code, needsShift) }
                }
            }
        }
        return Keyboard(characters: characters)
    }

    /// Nil when this keyboard has no such key.
    func key(_ combo: KeyCombo) -> (code: CGKeyCode, flags: CGEventFlags)? {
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
        guard let found = characters[combo.key] else { return nil }
        if found.needsShift { flags.insert(.maskShift) }
        return (found.code, flags)
    }
}
