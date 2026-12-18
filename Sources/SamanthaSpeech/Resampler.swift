import AVFoundation

public final class Resampler {
    private let converter: AVAudioConverter
    private let input: AVAudioFormat
    private let output: AVAudioFormat

    public init(from: Double, to: Double) {
        input = AVAudioFormat(standardFormatWithSampleRate: from, channels: 1)!
        output = AVAudioFormat(standardFormatWithSampleRate: to, channels: 1)!
        converter = AVAudioConverter(from: input, to: output)!
    }

    public func convert(_ samples: [Float], isLast: Bool = false) throws -> [Float] {
        guard !samples.isEmpty || isLast else { return [] }
        let source = AVAudioPCMBuffer.mono(samples, input)
        let room = Double(samples.count) * output.sampleRate / input.sampleRate + 4_096
        let result = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: AVAudioFrameCount(room))!
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = samples.isEmpty ? nil : source
        var error: NSError?
        converter.convert(to: result, error: &error) { _, status in
            if let buffer = pending {
                pending = nil
                status.pointee = .haveData
                return buffer
            }
            status.pointee = isLast ? .endOfStream : .noDataNow
            return nil
        }
        if let error { throw error }
        return result.samples
    }
}

extension AVAudioPCMBuffer {
    package static func mono(_ samples: [Float], _ format: AVAudioFormat) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(samples.count, 1)))!
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { buffer.floatChannelData![0].update(from: base, count: samples.count) }
        }
        return buffer
    }

    package var samples: [Float] { Array(UnsafeBufferPointer(start: floatChannelData![0], count: Int(frameLength))) }
}
