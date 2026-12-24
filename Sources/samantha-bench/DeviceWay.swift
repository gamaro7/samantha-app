import AVFoundation
import CoreAudio
import SamanthaSpeech
import os

struct ChosenDevices {
    let microphone: AudioObject
    let speaker: AudioObject
}

enum DeviceWay: String, CaseIterable, Codable {
    case today, buses, deviceID, joined, joinedFirst, two, twoDefault, unit, uncancelled

    var words: String {
        switch self {
        case .today: "one engine on the Mac's own devices, as she works now, in silence"
        case .buses: "one engine, a device set on each of the two buses of its voice unit"
        case .deviceID: "one engine, setDeviceID on its input and its output"
        case .joined: "one engine, on a private device that joins the two"
        case .joinedFirst: "the same, chosen before echo cancellation is turned on"
        case .two: "two engines, the listening one knows the chosen speaker"
        case .twoDefault: "two engines, the listening one keeps the Mac's speaker"
        case .unit: "the voice unit by itself, a device set on each bus before it starts"
        case .uncancelled: "two engines without echo cancellation, to compare with"
        }
    }

    func start(_ chosen: ChosenDevices) throws -> any DeviceRig { self == .unit ? try UnitRig(chosen) : try EngineRig(self, chosen) }
}

protocol DeviceRig: AnyObject {
    var heard: RingBuffer { get }
    var voice: PretendVoice { get }
    var hears: AudioStreamBasicDescription { get }
    var speaks: AudioStreamBasicDescription { get }
    var microphone: AudioObject? { get }
    var speaker: AudioObject? { get }
    var changes: [ContinuousClock.Instant] { get }
    var isRunning: Bool { get }
    func startAgain() throws
    func stop()
}

final class PretendVoice: Sendable {
    static let format = AVAudioFormat(standardFormatWithSampleRate: PretendRoom.rate, channels: 1)!

    private struct Words {
        var waiting: [Float] = []
        var hear: (@Sendable ([Float]) -> Void)?
    }
    private let words = OSAllocatedUnfairLock(initialState: Words())

    func say(_ samples: [Float]) { words.withLock { $0.waiting += samples } }
    func overhear(_ hear: @escaping @Sendable ([Float]) -> Void) { words.withLock { $0.hear = hear } }

    func speak(into list: UnsafeMutablePointer<AudioBufferList>, frames: Int) {
        let (sound, hear) = words.withLock { words in
            let next = Array(words.waiting.prefix(frames))
            words.waiting.removeFirst(next.count)
            return (next + [Float](repeating: 0, count: frames - next.count), words.hear)
        }
        sound.withUnsafeBytes { list.pointee.mBuffers.mData!.copyMemory(from: $0.baseAddress!, byteCount: $0.count) }
        hear?(sound)
    }
}

final class EngineRig: DeviceRig {
    let heard = RingBuffer(capacity: 1 << 17), voice = PretendVoice()
    private var joined: AudioObject?
    private var observers: [any NSObjectProtocol] = []
    private let listening = AVAudioEngine(), playing: AVAudioEngine
    private let noticed = OSAllocatedUnfairLock(initialState: [ContinuousClock.Instant]())

    private var engines: [AVAudioEngine] { listening === playing ? [listening] : [listening, playing] }
    var changes: [ContinuousClock.Instant] { noticed.withLock { $0 } }
    var isRunning: Bool { engines.allSatisfy(\.isRunning) }
    var hears: AudioStreamBasicDescription { listening.inputNode.outputFormat(forBus: 0).streamDescription.pointee }
    var speaks: AudioStreamBasicDescription { playing.outputNode.outputFormat(forBus: 0).streamDescription.pointee }
    var microphone: AudioObject? { listening.inputNode.audioUnit?.device(onBus: listening.inputNode.isVoiceProcessingEnabled ? 1 : 0) }
    var speaker: AudioObject? { playing.outputNode.audioUnit?.device(onBus: 0) }

    init(_ way: DeviceWay, _ chosen: ChosenDevices) throws {
        playing = [.two, .twoDefault, .uncancelled].contains(way) ? AVAudioEngine() : listening
        let input = listening.inputNode
        if way == .joinedFirst { try input.audioUnit?.use(try join(chosen), onBus: 0) }
        if way != .uncancelled {
            try input.setVoiceProcessingEnabled(true)
            input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
        }
        switch way {
        case .today, .joinedFirst, .unit: break
        case .buses, .two:
            try input.audioUnit?.use(chosen.microphone, onBus: 1)
            try listening.outputNode.audioUnit?.use(chosen.speaker, onBus: 0)
        case .deviceID:
            try input.auAudioUnit.setDeviceID(chosen.microphone.id)
            try listening.outputNode.auAudioUnit.setDeviceID(chosen.speaker.id)
        case .joined: try input.audioUnit?.use(try join(chosen), onBus: 1)
        case .twoDefault: try input.audioUnit?.use(chosen.microphone, onBus: 1)
        case .uncancelled: try input.audioUnit?.use(chosen.microphone, onBus: 0)
        }
        if playing !== listening { try playing.outputNode.audioUnit?.use(chosen.speaker, onBus: 0) }
        try connect()
        for engine in engines {
            observers.append(NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [noticed] _ in noticed.withLock { $0.append(.now) } })
            engine.prepare()
            try engine.start()
        }
    }

    func startAgain() throws { for engine in engines where !engine.isRunning { try engine.start() } }

    func stop() {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        for engine in engines { engine.stop() }
        if let joined { AudioHardwareDestroyAggregateDevice(joined.id) }
    }

    private func join(_ chosen: ChosenDevices) throws -> AudioObject {
        let both = try PrivateDevice.make(of: [chosen.microphone, chosen.speaker])
        joined = both
        return both
    }

    private func connect() throws {
        let format = listening.inputNode.outputFormat(forBus: 0), sink = heard.makeSink()
        guard format.sampleRate > 0, format.channelCount > 0 else { throw BenchError("the microphone has no format") }
        listening.attach(sink)
        listening.connect(listening.inputNode, to: sink, format: format)
        let speaking = AVAudioSourceNode(format: PretendVoice.format) { [voice] _, _, frames, list in
            voice.speak(into: list, frames: Int(frames))
            return noErr
        }
        playing.attach(speaking)
        if playing === listening { playing.connect(playing.mainMixerNode, to: playing.outputNode, format: format) }
        playing.connect(speaking, to: playing.mainMixerNode, format: PretendVoice.format)
    }
}

final class UnitRig: DeviceRig {
    let heard = RingBuffer(capacity: 1 << 17), voice = PretendVoice()
    let changes: [ContinuousClock.Instant] = []
    private let unit: AudioUnit
    private let buffer = AVAudioPCMBuffer(pcmFormat: PretendVoice.format, frameCapacity: 8_192)!

    var hears: AudioStreamBasicDescription { unit.value(kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, bus: 1, or: AudioStreamBasicDescription()) }
    var speaks: AudioStreamBasicDescription { unit.value(kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, bus: 0, or: AudioStreamBasicDescription()) }
    var microphone: AudioObject? { unit.device(onBus: 1) }
    var speaker: AudioObject? { unit.device(onBus: 0) }
    var isRunning: Bool { unit.value(kAudioOutputUnitProperty_IsRunning, kAudioUnitScope_Global, bus: 0, or: UInt32(0)) != 0 }

    init(_ chosen: ChosenDevices) throws {
        var kind = AudioComponentDescription(
            componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_VoiceProcessingIO, componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0,
            componentFlagsMask: 0)
        var made: AudioUnit?
        guard let component = AudioComponentFindNext(nil, &kind) else { throw BenchError("macOS has no voice unit") }
        try check(AudioComponentInstanceNew(component, &made), "making the voice unit")
        unit = made!
        try unit.set(kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, bus: 1, UInt32(1))
        try unit.set(kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, bus: 0, UInt32(1))
        try unit.use(chosen.microphone, onBus: 1)
        try unit.use(chosen.speaker, onBus: 0)
        try unit.set(
            kAUVoiceIOProperty_OtherAudioDuckingConfiguration, kAudioUnitScope_Global, bus: 0,
            AUVoiceIOOtherAudioDuckingConfiguration(mEnableAdvancedDucking: false, mDuckingLevel: .min))
        try unit.set(kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, bus: 1, PretendVoice.format.streamDescription.pointee)
        try unit.set(kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, bus: 0, PretendVoice.format.streamDescription.pointee)
        let own = Unmanaged.passUnretained(self).toOpaque()
        try unit.set(kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, bus: 1, AURenderCallbackStruct(inputProc: { own, flags, at, bus, frames, _ in
            Unmanaged<UnitRig>.fromOpaque(own).takeUnretainedValue().hear(flags, at, bus, frames)
        }, inputProcRefCon: own))
        try unit.set(kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, bus: 0, AURenderCallbackStruct(inputProc: { own, _, _, _, frames, list in
            Unmanaged<UnitRig>.fromOpaque(own).takeUnretainedValue().voice.speak(into: list!, frames: Int(frames))
            return noErr
        }, inputProcRefCon: own))
        try check(AudioUnitInitialize(unit), "preparing the voice unit")
        try startAgain()
    }

    func startAgain() throws { try check(AudioOutputUnitStart(unit), "starting the voice unit") }

    func stop() {
        AudioOutputUnitStop(unit)
        AudioUnitUninitialize(unit)
    }

    private func hear(_ flags: UnsafeMutablePointer<AudioUnitRenderActionFlags>, _ at: UnsafePointer<AudioTimeStamp>, _ bus: UInt32, _ frames: UInt32) -> OSStatus {
        buffer.frameLength = frames
        let status = AudioUnitRender(unit, flags, at, bus, frames, buffer.mutableAudioBufferList)
        if status == noErr { heard.write(buffer.floatChannelData![0], count: Int(frames)) }
        return status
    }
}

enum PrivateDevice {
    static func make(of devices: [AudioObject], uid: String = "samantha-bench-\(UUID().uuidString)") throws -> AudioObject {
        let uids = devices.compactMap { $0.text(kAudioDevicePropertyDeviceUID) }
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Samantha bench", kAudioAggregateDeviceUIDKey: uid, kAudioAggregateDeviceIsPrivateKey: 1,
            kAudioAggregateDeviceMainSubDeviceKey: uids[0],
            kAudioAggregateDeviceSubDeviceListKey: uids.map { [kAudioSubDeviceUIDKey: $0, kAudioSubDeviceDriftCompensationKey: $0 == uids[0] ? 0 : 1] },
        ]
        var id = AudioObjectID(kAudioObjectUnknown)
        try check(AudioHardwareCreateAggregateDevice(description as CFDictionary, &id), "joining the devices")
        let device = AudioObject(id)
        for _ in 0..<100 where device.list(kAudioDevicePropertyStreams).isEmpty { usleep(10_000) }
        return device
    }
}

final class DeviceListWatch: Sendable {
    private static let hear: AudioObjectPropertyListenerProc = { _, _, _, watch in
        Unmanaged<DeviceListWatch>.fromOpaque(watch!).takeUnretainedValue().noticed.withLock { $0.append(.now) }
        return noErr
    }

    private let noticed = OSAllocatedUnfairLock(initialState: [ContinuousClock.Instant]())
    var changes: [ContinuousClock.Instant] { noticed.withLock { $0 } }

    init() throws {
        var address = AudioObject.address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
        try check(AudioObjectAddPropertyListener(AudioObject.system.id, &address, Self.hear, Unmanaged.passUnretained(self).toOpaque()), "watching the devices")
    }

    func stop() {
        var address = AudioObject.address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
        AudioObjectRemovePropertyListener(AudioObject.system.id, &address, Self.hear, Unmanaged.passUnretained(self).toOpaque())
    }
}

extension AudioUnit {
    func value<T: BitwiseCopyable>(_ property: AudioUnitPropertyID, _ scope: AudioUnitScope, bus: AudioUnitElement, or missing: T) -> T {
        var value = missing, size = UInt32(MemoryLayout<T>.size)
        return AudioUnitGetProperty(self, property, scope, bus, &value, &size) == noErr ? value : missing
    }

    func set<T: BitwiseCopyable>(_ property: AudioUnitPropertyID, _ scope: AudioUnitScope, bus: AudioUnitElement, _ value: T, _ what: String = "setting up the voice unit") throws {
        var value = value
        try check(AudioUnitSetProperty(self, property, scope, bus, &value, UInt32(MemoryLayout<T>.size)), "\(what) on bus \(bus)")
    }

    func use(_ device: AudioObject, onBus bus: AudioUnitElement) throws {
        try set(kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, bus: bus, device.id, "choosing \(device.name)")
    }

    func device(onBus bus: AudioUnitElement) -> AudioObject {
        AudioObject(value(kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, bus: bus, or: kAudioObjectUnknown))
    }
}

func check(_ status: OSStatus, _ what: String) throws {
    if status != noErr { throw BenchError("\(what) failed with \(status)") }
}
