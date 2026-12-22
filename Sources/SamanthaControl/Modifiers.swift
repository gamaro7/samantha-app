import CoreGraphics
import SamanthaCore

enum Modifiers {
    private static let keys: [(flag: CGEventFlags, codes: [CGKeyCode])] = [
        (.maskCommand, [55, 54]), (.maskControl, [59, 62]), (.maskShift, [56, 60]), (.maskAlternate, [58, 61]),
    ]

    static func release(_ flags: CGEventFlags = [.maskCommand, .maskControl, .maskShift, .maskAlternate]) {
        let source = CGEventSource(stateID: .hidSystemState)
        for code in keys.filter({ flags.contains($0.flag) }).flatMap(\.codes) {
            let key = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false)
            key?.type = .flagsChanged
            key?.flags = []
            OwnInput.post(key)
        }
    }
}
