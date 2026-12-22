import AudioToolbox
import Foundation

public enum Flac {
    public struct Failure: Error, CustomStringConvertible {
        public let status: OSStatus
        public var description: String { "The Mac couldn’t encode her voice for the device (error \(status))" }
    }

    public static func encode(_ samples: [Float], rate: Double) throws -> Data {
        let file = FileManager.default.temporaryDirectory.appending(path: "samantha-voice-\(UUID().uuidString).flac")
        defer { try? FileManager.default.removeItem(at: file) }
        var flac = AudioStreamBasicDescription()
        (flac.mSampleRate, flac.mFormatID, flac.mChannelsPerFrame, flac.mFormatFlags) = (rate, kAudioFormatFLAC, 1, kAppleLosslessFormatFlag_16BitSourceData)
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try check(AudioFormatGetProperty(kAudioFormatProperty_FormatInfo, 0, nil, &size, &flac))
        var source = AudioStreamBasicDescription(
            mSampleRate: rate, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0)
        var made: ExtAudioFileRef?
        try check(ExtAudioFileCreateWithURL(file as CFURL, kAudioFileFLACType, &flac, nil, AudioFileFlags.eraseFile.rawValue, &made))
        guard let made else { throw Failure(status: kAudioFileUnspecifiedError) }
        var written = ExtAudioFileSetProperty(made, kExtAudioFileProperty_ClientDataFormat, UInt32(MemoryLayout<AudioStreamBasicDescription>.size), &source)
        if written == noErr {
            var copy = samples
            written = copy.withUnsafeMutableBytes { bytes in
                var list = AudioBufferList(mNumberBuffers: 1, mBuffers: AudioBuffer(mNumberChannels: 1, mDataByteSize: UInt32(bytes.count), mData: bytes.baseAddress))
                return ExtAudioFileWrite(made, UInt32(samples.count), &list)
            }
        }
        let closed = ExtAudioFileDispose(made)
        try check(written)
        try check(closed)
        return try Data(contentsOf: file)
    }

    private static func check(_ status: OSStatus) throws { if status != noErr { throw Failure(status: status) } }
}
