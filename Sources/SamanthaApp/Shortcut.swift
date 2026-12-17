import Carbon.HIToolbox
import SamanthaCore

/// The keys that call her, in any app. macOS needs no permission for this kind of shortcut.
@MainActor
final class Shortcut {
    enum Keys: String, CaseIterable, Codable {
        case controlOption, controlShift, optionShift, commandShift

        var name: String {
            switch self {
            case .controlOption: "⌃⌥ Space"
            case .controlShift: "⌃⇧ Space"
            case .optionShift: "⌥⇧ Space"
            case .commandShift: "⇧⌘ Space"
            }
        }

        fileprivate var modifiers: Int {
            switch self {
            case .controlOption: controlKey | optionKey
            case .controlShift: controlKey | shiftKey
            case .optionShift: optionKey | shiftKey
            case .commandShift: cmdKey | shiftKey
            }
        }
    }

    private var gesture = ShortcutGesture()
    private var key: EventHotKeyRef?
    private let act: (ShortcutGesture.Meaning) -> Void
    private let hold: (Bool) -> Void

    /// `hold` is told when the keys go down and come up.
    init(act: @escaping (ShortcutGesture.Meaning) -> Void, hold: @escaping (Bool) -> Void) {
        (self.act, self.hold) = (act, hold)
        var kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, me in
            let isPress = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let shortcut = Unmanaged<Shortcut>.fromOpaque(me!).takeUnretainedValue()
            MainActor.assumeIsolated { shortcut.handle(isPress) }
            return noErr
        }, kinds.count, &kinds, me, nil)
    }

    /// False when another app already has these keys.
    func use(_ keys: Keys) -> Bool {
        if let key { UnregisterEventHotKey(key) }
        key = nil
        let id = EventHotKeyID(signature: OSType(0x534D_4E54), id: 1)
        return RegisterEventHotKey(UInt32(kVK_Space), UInt32(keys.modifiers), id, GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &key) == noErr
    }

    private func handle(_ isPress: Bool) {
        hold(isPress)
        if let meaning = isPress ? gesture.press() : gesture.release() { act(meaning) }
    }
}
