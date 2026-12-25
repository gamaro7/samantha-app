import AVFoundation
import SamanthaCore

package final class PlainUnit {
    private typealias Render = (UnsafeMutablePointer<AudioUnitRenderActionFlags>, UnsafePointer<AudioTimeStamp>, UInt32, UnsafeMutablePointer<AudioBufferList>?) -> OSStatus

    private final class Work {
        let render: Render

        init(_ render: @escaping Render) { self.render = render }
    }

    package let unit: AudioUnit, device: AudioObject
    private let hears: Bool
    private var rate = 0.0, work: Work?

    package init(_ use: SoundUse, on device: AudioObject) throws {
        var kind = AudioComponentDescription(
            componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_HALOutput, componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0, componentFlagsMask: 0
        ), made: AudioUnit?
        try Self.check(AudioComponentInstanceNew(AudioComponentFindNext(nil, &kind)!, &made))
        (unit, self.device, hears) = (made!, device, use == .microphone)
        if hears {
            try unit.set(kAudioOutputUnitProperty_EnableIO, in: kAudioUnitScope_Input, onBus: 1, to: UInt32(1))
            try unit.set(kAudioOutputUnitProperty_EnableIO, in: kAudioUnitScope_Output, onBus: 0, to: UInt32(0))
        }
        try unit.use(device, onBus: 0)
    }

    deinit {
        AudioOutputUnitStop(unit)
        AudioUnitUninitialize(unit)
        AudioComponentInstanceDispose(unit)
    }

    package var isRunning: Bool { unit.value(kAudioOutputUnitProperty_IsRunning, onBus: 0, or: UInt32(0)) != 0 && format.mSampleRate == rate }

    package var mostFrames: UInt32 { UInt32(device.value(kAudioDevicePropertyBufferFrameSizeRange, or: AudioValueRange(mMinimum: 0, mMaximum: 4_096)).mMaximum) }

    package var delay: Duration {
        let output = kAudioObjectPropertyScopeOutput
        let own = [kAudioDevicePropertyBufferFrameSize, kAudioDevicePropertySafetyOffset, kAudioDevicePropertyLatency].map { device.value($0, in: output, or: UInt32(0)) }
        let stream = device.list(kAudioDevicePropertyStreams, in: output).first?.value(kAudioStreamPropertyLatency, or: UInt32(0)) ?? 0
        return .seconds(Double(own.reduce(stream, +)) / rate)
    }

    private var bus: AudioUnitElement { hears ? 1 : 0 }
    private var format: AudioStreamBasicDescription {
        unit.value(kAudioUnitProperty_StreamFormat, in: hears ? kAudioUnitScope_Input : kAudioUnitScope_Output, onBus: bus, or: AudioStreamBasicDescription())
    }

    package func prepare() throws -> AVAudioFormat {
        let device = format
        guard device.mSampleRate > 0, device.mChannelsPerFrame > 0,
            let mine = AVAudioFormat(standardFormatWithSampleRate: device.mSampleRate, channels: hears ? 1 : min(device.mChannelsPerFrame, 2))
        else { throw AudioEngine.Failure.refused(kAudioUnitErr_FormatNotSupported) }
        try unit.set(kAudioUnitProperty_StreamFormat, in: hears ? kAudioUnitScope_Output : kAudioUnitScope_Input, onBus: bus, to: mine.streamDescription.pointee)
        rate = mine.sampleRate
        return mine
    }

    package func hear(into ring: RingBuffer, as format: AVAudioFormat) throws {
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: mostFrames)!, list = buffer.mutableAudioBufferList, samples = buffer.floatChannelData![0]
        try start(kAudioOutputUnitProperty_SetInputCallback) { [unit] flags, time, frames, _ in
            guard frames <= buffer.frameCapacity else { return kAudioUnitErr_TooManyFramesToProcess }
            list.pointee.mBuffers.mDataByteSize = frames * UInt32(MemoryLayout<Float>.size)
            let status = AudioUnitRender(unit, flags, time, 1, frames, list)
            if status == noErr { ring.write(samples, count: Int(frames)) }
            return status
        }
    }

    package func speak(_ sound: @escaping AVAudioEngineManualRenderingBlock) throws {
        try start(kAudioUnitProperty_SetRenderCallback) { _, _, frames, list in
            var status = noErr
            guard let list, sound(frames, list, &status) == .success else { return kAudioUnitErr_CannotDoInCurrentContext }
            return noErr
        }
    }

    private func start(_ callback: AudioUnitPropertyID, _ render: @escaping Render) throws {
        let work = Work(render)
        self.work = work
        try unit.set(callback, onBus: 0, to: AURenderCallbackStruct(
            inputProc: { work, flags, time, _, frames, list in Unmanaged<Work>.fromOpaque(work).takeUnretainedValue().render(flags, time, frames, list) },
            inputProcRefCon: Unmanaged.passUnretained(work).toOpaque()
        ))
        try Self.check(AudioUnitInitialize(unit))
        try Self.check(AudioOutputUnitStart(unit))
    }

    private static func check(_ status: OSStatus) throws { if status != noErr { throw AudioEngine.Failure.refused(status) } }
}
