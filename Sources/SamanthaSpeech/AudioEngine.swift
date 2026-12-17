import AVFoundation
import SamanthaCore

/// The microphone and the speaker together, so Apple's echo cancellation can take her own voice out of what she hears.
public actor AudioEngine {
    public enum Failure: Error { case noMicrophone, noPermission }

    /// 512 samples at 16 kHz, and when the last of them was heard.
    public struct Frame: Sendable {
        public let samples: [Float]
        public let heard: ContinuousClock.Instant
    }

    public static let listeningRate = 16_000.0

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let voiceFormat = AVAudioFormat(standardFormatWithSampleRate: KokoroVoice.sampleRate, channels: 1)!
    private var reader: Task<Void, Never>?

    public init() {}

    public static func askForMicrophone() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    public var inputDescription: String {
        let format = engine.inputNode.outputFormat(forBus: 0)
        return "\(AVCaptureDevice.default(for: .audio)?.localizedName ?? "none"), \(Int(format.sampleRate)) Hz, \(format.channelCount) channels"
    }

    /// Starts listening. The stream ends when `stop` is called.
    public func start(cancelEcho: Bool = true) throws -> AsyncStream<Frame> {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { throw Failure.noPermission }
        let input = engine.inputNode
        try input.setVoiceProcessingEnabled(cancelEcho)
        if cancelEcho {
            // Leave the volume of other apps alone as far as macOS allows.
            input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Failure.noMicrophone }

        let ring = RingBuffer(capacity: Int(format.sampleRate))  // About a second.
        let sink = AVAudioSinkNode { _, frames, list in
            // With voice processing on there can be several channels. The first is the cleaned-up voice.
            guard let data = list.pointee.mBuffers.mData else { return noErr }
            ring.write(data.assumingMemoryBound(to: Float.self), count: Int(frames))
            return noErr
        }
        engine.attach(sink)
        engine.connect(input, to: sink, format: format)
        if player.engine == nil { engine.attach(player) }
        engine.connect(player, to: engine.mainMixerNode, format: voiceFormat)
        engine.prepare()
        try engine.start()

        let (frames, frame) = AsyncStream.makeStream(of: Frame.self)
        let rate = format.sampleRate
        reader = Task.detached(priority: .high) {
            let resampler = Resampler(from: rate, to: Self.listeningRate)
            var waiting: [Float] = []
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(8))
                waiting += (try? resampler.convert(ring.read())) ?? []
                let now = ContinuousClock.now
                while waiting.count >= VoiceDetector.frameSamples {
                    let samples = Array(waiting.prefix(VoiceDetector.frameSamples))
                    waiting.removeFirst(VoiceDetector.frameSamples)
                    frame.yield(Frame(samples: samples, heard: now - .seconds(Double(waiting.count) / Self.listeningRate)))
                }
            }
            frame.finish()
        }
        return frames
    }

    public func stop() {
        reader?.cancel()
        player.stop()
        engine.stop()
    }

    // MARK: - Speaking

    /// Adds speech to the end of what is playing. 24 kHz mono.
    public func play(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        player.scheduleBuffer(.mono(samples, voiceFormat), completionHandler: nil)
        if !player.isPlaying { player.play() }
    }

    /// Goes quiet at once and forgets what was still to be said.
    public func silence() { player.stop() }
}
