import AudioToolbox
import CoreAudio
import Synchronization

package final class DeviceKeeper: Sendable {
    package struct Place: @unchecked Sendable, Equatable {
        let unit: AudioUnit, bus: AudioUnitElement, device: AudioObject

        package init(unit: AudioUnit, bus: AudioUnitElement, device: AudioObject) { (self.unit, self.bus, self.device) = (unit, bus, device) }
    }

    private let places = Mutex<[Place]>([])
    private let left = Atomic(false)
    private let told: AsyncStream<Void>.Continuation
    let changes: AsyncStream<Void>

    package init() { (changes, told) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1)) }

    var hasLeft: Bool { left.load(ordering: .acquiring) }

    package func keep(_ places: [Place], plain units: [AudioUnit] = []) throws {
        self.places.withLock { $0 = places }
        left.store(false, ordering: .releasing)
        for unit in Set(places.map(\.unit)) {
            AudioUnitAddPropertyListener(unit, kAudioOutputUnitProperty_CurrentDevice, Self.unitMoved, own)
            AudioUnitAddRenderNotify(unit, Self.silence, own)
        }
        for unit in units { AudioUnitAddPropertyListener(unit, kAudioUnitProperty_StreamFormat, Self.formatChanged, own) }
        for device in Set(places.map(\.device)) { watch(device, true) }
        lookAtDevices()
        guard !hasLeft else { throw AudioEngine.Failure.left }
    }

    package func letGo() {
        let places = places.withLock { places in
            defer { places = [] }
            return places
        }
        for unit in Set(places.map(\.unit)) {
            AudioUnitRemovePropertyListenerWithUserData(unit, kAudioOutputUnitProperty_CurrentDevice, Self.unitMoved, own)
            AudioUnitRemoveRenderNotify(unit, Self.silence, own)
        }
        for device in Set(places.map(\.device)) { watch(device, false) }
    }

    func lookAtDevices() { leave { !$0.device.isAlive } }

    private var own: UnsafeMutableRawPointer { Unmanaged.passUnretained(self).toOpaque() }

    private func leave(if isLost: (Place) -> Bool) {
        let now = places.withLock { $0 }
        guard now.contains(where: isLost), places.withLock({ $0 == now }), !left.exchange(true, ordering: .acquiringAndReleasing) else { return }
        told.yield()
    }

    private func watch(_ device: AudioObject, _ on: Bool) {
        var address = AudioObject.address(kAudioDevicePropertyDeviceIsAlive, kAudioObjectPropertyScopeGlobal)
        if on { AudioObjectAddPropertyListener(device.id, &address, Self.deviceChanged, own) } else { AudioObjectRemovePropertyListener(device.id, &address, Self.deviceChanged, own) }
    }

    private static func this(_ own: UnsafeMutableRawPointer) -> DeviceKeeper { Unmanaged<DeviceKeeper>.fromOpaque(own).takeUnretainedValue() }

    private static let unitMoved: AudioUnitPropertyListenerProc = { own, unit, _, _, _ in
        this(own).leave { $0.unit == unit && unit.device(onBus: $0.bus) != $0.device }
    }

    private static let formatChanged: AudioUnitPropertyListenerProc = { own, _, _, _, _ in this(own).told.yield() }

    private static let deviceChanged: AudioObjectPropertyListenerProc = { _, _, _, own in
        if let own { this(own).lookAtDevices() }
        return noErr
    }

    private static let silence: AURenderCallback = { own, flags, _, _, _, buffers in
        guard flags.pointee.contains(.unitRenderAction_PostRender), let buffers, this(own).hasLeft else { return noErr }
        for buffer in UnsafeMutableAudioBufferListPointer(buffers) { if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) } }
        return noErr
    }
}
