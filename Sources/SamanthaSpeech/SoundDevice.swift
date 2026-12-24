import CoreAudio
import SamanthaCore

public struct SoundDevice: Codable, Hashable, Sendable {
    public let uid: String, name: String

    public init(uid: String, name: String) { (self.uid, self.name) = (uid, name) }

    init?(_ device: AudioObject) {
        guard let uid = device.uid, let name = device.name else { return nil }
        self.init(uid: uid, name: name)
    }
}

public struct SoundDevices: Equatable, Sendable {
    public struct Side: Equatable, Sendable {
        public let macs: SoundDevice?, all: [SoundDevice]

        public init(macs: SoundDevice?, all: [SoundDevice]) { (self.macs, self.all) = (macs, all) }

        public func find(_ uid: String) -> SoundDevice? { all.first { $0.uid == uid } }
    }

    private let microphones: Side, speakers: Side

    public init(microphones: Side, speakers: Side) { (self.microphones, self.speakers) = (microphones, speakers) }

    public subscript(use: SoundUse) -> Side { use == .microphone ? microphones : speakers }

    public static var now: Self {
        let connected = AudioObject.connected
        func side(_ use: SoundUse) -> Side {
            Side(macs: SoundDevice(.macs(use)), all: connected.filter { $0.serves(as: use) }.compactMap(SoundDevice.init))
        }
        return Self(microphones: side(.microphone), speakers: side(.speaker))
    }
}

extension AudioObject {
    package static func macs(_ use: SoundUse) -> AudioObject {
        AudioObject(system.value(use == .microphone ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice, or: kAudioObjectUnknown))
    }

    func serves(as use: SoundUse) -> Bool {
        let scope = use == .microphone ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput
        guard value(kAudioDevicePropertyDeviceCanBeDefaultDevice, in: scope, or: UInt32(0)) != 0, !terminals(scope).isEmpty else { return false }
        return use == .speaker || !hearsOnlyItself
    }

    private var hearsOnlyItself: Bool {
        let inputs = terminals(kAudioObjectPropertyScopeInput), outputs = terminals(kAudioObjectPropertyScopeOutput)
        return AudioEngine.hasCancelledEcho && inputs.count == 1 && !outputs.isEmpty && (outputs + [kAudioStreamTerminalTypeUnknown]).contains(inputs[0])
    }

    private func terminals(_ scope: AudioObjectPropertyScope) -> [UInt32] {
        list(kAudioDevicePropertyStreams, in: scope).map { $0.value(kAudioStreamPropertyTerminalType, or: kAudioStreamTerminalTypeUnknown) }
    }
}
