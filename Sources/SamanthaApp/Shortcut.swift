import Carbon.HIToolbox
import SamanthaCore

/// Ctrl+Option+Space, in any app. macOS needs no permission for this kind of shortcut.
@MainActor
final class Shortcut {
    private var gesture = ShortcutGesture()
    private let act: (ShortcutGesture.Meaning) -> Void
    private let hold: (Bool) -> Void

    /// `hold` is told when the keys go down and come up. Nil when another app already has this shortcut.
    init?(act: @escaping (ShortcutGesture.Meaning) -> Void, hold: @escaping (Bool) -> Void) {
        (self.act, self.hold) = (act, hold)
        var key: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x534D_4E54), id: 1)
        guard RegisterEventHotKey(
            UInt32(kVK_Space), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &key) == noErr
        else { return nil }
        var kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        let me = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, me in
            let isPress = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let shortcut = Unmanaged<Shortcut>.fromOpaque(me!).takeUnretainedValue()
            MainActor.assumeIsolated { shortcut.handle(isPress) }
            return noErr
        }, kinds.count, &kinds, me, nil)
    }

    private func handle(_ isPress: Bool) {
        hold(isPress)
        if let meaning = isPress ? gesture.press() : gesture.release() { act(meaning) }
    }
}
