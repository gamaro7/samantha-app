import CoreAudio
import Foundation

enum OldSamantha {
    static func isListening() -> Bool {
        processes().contains { number($0, kAudioProcessPropertyIsRunningInput) == 1 && isOld(arguments(of: pid_t(number($0, kAudioProcessPropertyPID)))) }
    }

    static func isOld(_ arguments: [String]) -> Bool {
        arguments.contains { $0.hasSuffix("/bin/samantha") || $0.contains("/tools/samantha/") }
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private static func processes() -> [AudioObjectID] {
        var address = address(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func number(_ process: AudioObjectID, _ selector: AudioObjectPropertySelector) -> UInt32 {
        var address = address(selector), value: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(process, &address, 0, nil, &size, &value)
        return value
    }

    static func arguments(of pid: pid_t) -> [String] {
        var name = [CTL_KERN, KERN_PROCARGS2, pid], size = 0
        guard sysctl(&name, 3, nil, &size, nil, 0) == 0, size > 4 else { return [] }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, 3, &bytes, &size, nil, 0) == 0, size > 4 else { return [] }
        let count = bytes.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
        return bytes[4..<size].split(separator: 0).prefix(count + 1).map { String(decoding: $0, as: UTF8.self) }
    }
}
