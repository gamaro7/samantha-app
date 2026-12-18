import AVFoundation

enum SystemVoice {
    static func speak(_ sentence: String) -> AsyncThrowingStream<[Float], Error> {
        AsyncThrowingStream { continuation in
            let utterance = AVSpeechUtterance(string: sentence)
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
            let synthesizer = AVSpeechSynthesizer()
            let converter = Converter()
            synthesizer.write(utterance) { buffer in
                guard let buffer = buffer as? AVAudioPCMBuffer, buffer.frameLength > 0 else {
                    withExtendedLifetime(synthesizer) { continuation.finish() }
                    return
                }
                continuation.yield(converter.convert(buffer))
            }
        }
    }

    private final class Converter: @unchecked Sendable {
        private var resampler: Resampler?

        func convert(_ buffer: AVAudioPCMBuffer) -> [Float] {
            let used = resampler ?? Resampler(from: buffer.format.sampleRate, to: KokoroVoice.sampleRate)
            resampler = used
            return (try? used.convert(buffer.mono)) ?? []
        }
    }
}

extension AVAudioPCMBuffer {
    fileprivate var mono: [Float] {
        let count = Int(frameLength), step = format.isInterleaved ? Int(format.channelCount) : 1
        if let data = floatChannelData { return (0..<count).map { data[0][$0 * step] } }
        if let data = int16ChannelData { return (0..<count).map { Float(data[0][$0 * step]) / 32_768 } }
        if let data = int32ChannelData { return (0..<count).map { Float(data[0][$0 * step]) / 2_147_483_648 } }
        return []
    }
}
