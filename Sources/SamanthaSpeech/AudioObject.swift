import AudioToolbox
import CoreAudio

package struct AudioObject: Hashable, Sendable {
    package static let system = AudioObject(AudioObjectID(kAudioObjectSystemObject))

    package let id: AudioObjectID

    package init(_ id: AudioObjectID) { self.id = id }

    package func value<T: BitwiseCopyable>(
        _ selector: AudioObjectPropertySelector, in scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, or missing: T
    ) -> T {
        var address = Self.address(selector, scope), value = missing, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : missing
    }

    package func list(_ selector: AudioObjectPropertySelector, in scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObject] {
        var address = Self.address(selector, scope), size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: kAudioObjectUnknown, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.size).map(AudioObject.init)
    }

    package func text(_ selector: AudioObjectPropertySelector) -> String? {
        var address = Self.address(selector, kAudioObjectPropertyScopeGlobal)
        var text: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &text) == noErr else { return nil }
        return text?.takeRetainedValue() as String?
    }

    package static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}

extension AudioObject {
    package static var connected: [AudioObject] { system.list(kAudioHardwarePropertyDevices).filter(\.isAlive) }

    package var isAlive: Bool { value(kAudioDevicePropertyDeviceIsAlive, or: UInt32(0)) != 0 }
    package var uid: String? { text(kAudioDevicePropertyDeviceUID) }
    package var name: String? { text(kAudioObjectPropertyName) }
}

extension AudioUnit {
    package func use(_ device: AudioObject, onBus bus: AudioUnitElement) throws {
        try set(kAudioOutputUnitProperty_CurrentDevice, onBus: bus, to: device.id)
        guard self.device(onBus: bus) == device else { throw AudioEngine.Failure.refused(noErr) }
    }

    package func device(onBus bus: AudioUnitElement) -> AudioObject { AudioObject(value(kAudioOutputUnitProperty_CurrentDevice, onBus: bus, or: kAudioObjectUnknown)) }

    func value<T: BitwiseCopyable>(_ property: AudioUnitPropertyID, in scope: AudioUnitScope = kAudioUnitScope_Global, onBus bus: AudioUnitElement, or missing: T) -> T {
        var value = missing, size = UInt32(MemoryLayout<T>.size)
        return AudioUnitGetProperty(self, property, scope, bus, &value, &size) == noErr ? value : missing
    }

    func set<T: BitwiseCopyable>(_ property: AudioUnitPropertyID, in scope: AudioUnitScope = kAudioUnitScope_Global, onBus bus: AudioUnitElement, to value: T) throws {
        var value = value
        let status = AudioUnitSetProperty(self, property, scope, bus, &value, UInt32(MemoryLayout<T>.size))
        guard status == noErr else { throw AudioEngine.Failure.refused(status) }
    }
}
