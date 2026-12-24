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
        var id = device.id
        let status = AudioUnitSetProperty(self, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, bus, &id, UInt32(MemoryLayout.size(ofValue: id)))
        guard status == noErr, self.device(onBus: bus) == device else { throw AudioEngine.Failure.refused(status) }
    }

    package func device(onBus bus: AudioUnitElement) -> AudioObject {
        var id = AudioObjectID(kAudioObjectUnknown), size = UInt32(MemoryLayout<AudioObjectID>.size)
        AudioUnitGetProperty(self, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, bus, &id, &size)
        return AudioObject(id)
    }
}
