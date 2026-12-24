import AppKit
import Carbon.HIToolbox
import SamanthaCore

@MainActor
public final class Shortcut {
    public enum Keys: String, CaseIterable, Codable, Sendable {
        case controlOption, controlOptionCommand, controlShiftCommand, optionShiftCommand

        var name: String {
            switch self {
            case .controlOption: "⌃⌥ Space"
            case .controlOptionCommand: "⌃⌥⌘ Space"
            case .controlShiftCommand: "⌃⇧⌘ Space"
            case .optionShiftCommand: "⌥⇧⌘ Space"
            }
        }

        fileprivate var modifiers: Int {
            switch self {
            case .controlOption: controlKey | optionKey
            case .controlOptionCommand: controlKey | optionKey | cmdKey
            case .controlShiftCommand: controlKey | shiftKey | cmdKey
            case .optionShiftCommand: optionKey | shiftKey | cmdKey
            }
        }

        var flags: NSEvent.ModifierFlags {
            switch self {
            case .controlOption: [.control, .option]
            case .controlOptionCommand: [.control, .option, .command]
            case .controlShiftCommand: [.control, .shift, .command]
            case .optionShiftCommand: [.option, .shift, .command]
            }
        }

        public var press: (code: Int64, modifiers: NSEvent.ModifierFlags) { (Int64(kVK_Space), flags) }

        func isUsedByMacOS(_ shortcuts: [String: Any]) -> Bool {
            let modifiers: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
            return shortcuts.values.contains { entry in
                guard let entry = entry as? [String: Any], entry["enabled"] as? Bool == true,
                    let keys = (entry["value"] as? [String: Any])?["parameters"] as? [Int], keys.count == 3, keys[1] == kVK_Space
                else { return false }
                return NSEvent.ModifierFlags(rawValue: UInt(keys[2])).intersection(modifiers) == flags
            }
        }
    }

    private static var macOSShortcuts: [String: Any] {
        CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString) as? [String: Any] ?? [:]
    }

    private var gesture = ShortcutGesture()
    private var key: EventHotKeyRef?
    private let act: (ShortcutGesture.Meaning) -> Void
    private let hold: (Bool) -> Void

    public init(act: @escaping (ShortcutGesture.Meaning) -> Void, hold: @escaping (Bool) -> Void) {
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

    func letGo() {
        if let key { UnregisterEventHotKey(key) }
        key = nil
    }

    public func use(_ keys: Keys) -> Bool {
        letGo()
        guard !keys.isUsedByMacOS(Self.macOSShortcuts) else { return false }
        let id = EventHotKeyID(signature: OSType(0x534D_4E54), id: 1)
        return RegisterEventHotKey(UInt32(kVK_Space), UInt32(keys.modifiers), id, GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &key) == noErr
    }

    private func handle(_ isPress: Bool) {
        hold(isPress)
        if let meaning = isPress ? gesture.press() : gesture.release() { act(meaning) }
    }
}
