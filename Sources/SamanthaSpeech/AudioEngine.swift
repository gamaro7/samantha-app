import AVFoundation
import CoreAudio
import SamanthaCore

/// Plays speech. Separate from the engine so tests can listen without a loudspeaker.
public protocol SpeechOutput: Sendable {
    /// Adds speech to the end of what is playing. 24 kHz mono. `played` is called once it has been heard to the end,
    /// and never for speech that was dropped.
    func play(_ samples: [Float], played: @escaping @Sendable () -> Void) async
    func hold(_ on: Bool) async
    /// Goes quiet at once and drops what was still to be said.
    func silence() async
}

/// The microphone and the speaker together, so Apple's echo cancellation can take her own voice out of what she hears.
/// Follows the devices chosen in System Settings, also when they change halfway.
public actor AudioEngine: SpeechOutput {
    public enum Failure: Error { case noMicrophone, noPermission }

    /// 512 samples at 16 kHz, and when the last of them was heard.
    public struct Frame: Sendable {
        public let samples: [Float]
        public let heard: ContinuousClock.Instant

        public init(samples: [Float], heard: ContinuousClock.Instant) { (self.samples, self.heard) = (samples, heard) }

        /// Loudness from 0 to 1, on a scale that suits the eye.
        public var level: Float {
            let power = samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))
            return min(max((10 * log10(power + 1e-9) + 55) / 40, 0), 1)
        }
    }

    public enum Change: Equatable, Sendable {
        /// The device changed. Speech that was playing has to be played again.
        case restarted(microphone: String?)
        case failed
    }

    public static let listeningRate = 16_000.0

    public nonisolated let frames: AsyncStream<Frame>
    public nonisolated let changes: AsyncStream<Change>
    private let frame: AsyncStream<Frame>.Continuation
    private let change: AsyncStream<Change>.Continuation

    private var engine = AVAudioEngine()
    private var player = AVAudioPlayerNode()
    private let voiceFormat = AVAudioFormat(standardFormatWithSampleRate: KokoroVoice.sampleRate, channels: 1)!
    private var reader: Task<Void, Never>?
    private var isOn = false
    private var isHeld = false
    /// The last attempt to start failed, so nothing will be played again later.
    private var isBroken = false
    private var isListening = false
    /// Counts up each time everything that was playing is dropped.
    private var round = 0
    private var cancelsEcho = true
    private var devices: [AudioDeviceID] = []
    private var restart: Task<Void, Never>?
    private var observer: (any NSObjectProtocol)?

    public init() {
        (frames, frame) = AsyncStream.makeStream()
        (changes, change) = AsyncStream.makeStream()
    }

    public static var isMicrophoneAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    public static func askForMicrophone() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    public var inputDescription: String {
        let format = engine.inputNode.outputFormat(forBus: 0)
        return "\(Self.microphoneName ?? "none"), \(Int(format.sampleRate)) Hz, \(format.channelCount) channels"
    }

    public static var microphoneName: String? { AVCaptureDevice.default(for: .audio)?.localizedName }
    public static var speakerName: String? {
        guard let device = defaultDevices.last, device != 0 else { return nil }
        var address = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    /// Starts the speaker, and the microphone when `listening`. Without it the microphone is truly off.
    /// Speech that was playing has to be played again.
    public func start(listening: Bool, cancelEcho: Bool = true) throws {
        (isListening, cancelsEcho) = (listening, cancelEcho)
        try build()
        if !isOn { watchDevices() }
        isOn = true
    }

    public func stop() {
        isOn = false
        tearDown()
    }

    // MARK: - Speaking

    public func play(_ samples: [Float], played: @escaping @Sendable () -> Void) {
        guard !samples.isEmpty, isOn, !isBroken else { return played() }
        // Between two devices. It is played again once the new one works.
        guard engine.isRunning else { return }
        let round = round
        player.scheduleBuffer(.mono(samples, voiceFormat), completionCallbackType: .dataPlayedBack) { [weak self] _ in
            // Stopping the player also ends up here.
            Task { if await self?.hasPlayed(round) == true { played() } }
        }
        if !isHeld, !player.isPlaying { player.play() }
    }

    /// An engine that stops by itself, because its device went away, reports everything as played too.
    private func hasPlayed(_ round: Int) -> Bool { round == self.round && engine.isRunning }

    public func hold(_ on: Bool) {
        isHeld = on
        guard engine.isRunning else { return }
        if on { player.pause() } else { player.play() }
    }

    public func silence() {
        isHeld = false
        round += 1
        player.stop()
    }

    // MARK: - Building

    private func tearDown() {
        reader?.cancel()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        round += 1
        player.stop()
        engine.stop()
    }

    /// A fresh engine each time. Changing devices under a running one leaves it in a bad state.
    private func build() throws {
        tearDown()
        isBroken = true
        (engine, player) = (AVAudioEngine(), AVAudioPlayerNode())
        devices = Self.defaultDevices
        engine.attach(player)
        if isListening { try connectMicrophone() }
        engine.connect(player, to: engine.mainMixerNode, format: voiceFormat)
        engine.prepare()
        try engine.start()
        isBroken = false
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            Task { await self?.devicesMayHaveChanged() }
        }
    }

    private func connectMicrophone() throws {
        guard Self.isMicrophoneAllowed else { throw Failure.noPermission }
        let input = engine.inputNode
        try input.setVoiceProcessingEnabled(cancelsEcho)
        if cancelsEcho {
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

        let rate = format.sampleRate
        reader = Task.detached(priority: .high) { [frame] in
            let resampler = Resampler(from: rate, to: Self.listeningRate)
            var waiting: [Float] = []
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16), tolerance: .milliseconds(4))
                waiting += (try? resampler.convert(ring.read())) ?? []
                let now = ContinuousClock.now
                while waiting.count >= VoiceDetector.frameSamples {
                    let samples = Array(waiting.prefix(VoiceDetector.frameSamples))
                    waiting.removeFirst(VoiceDetector.frameSamples)
                    frame.yield(Frame(samples: samples, heard: now - .seconds(Double(waiting.count) / Self.listeningRate)))
                }
            }
        }
    }

    // MARK: - Devices

    private static let watched = [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice]

    private static var defaultDevices: [AudioDeviceID] {
        watched.map { selector in
            var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var device = AudioDeviceID(), size = UInt32(MemoryLayout<AudioDeviceID>.size)
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
            return device
        }
    }

    private func watchDevices() {
        for selector in Self.watched {
            var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, nil) { [weak self] _, _ in
                Task { await self?.devicesMayHaveChanged() }
            }
        }
    }

    /// One change sends several notices, and starting the engine can send one too.
    private func devicesMayHaveChanged() {
        restart?.cancel()
        restart = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, isOn, !engine.isRunning || devices != Self.defaultDevices else { return }
            do {
                try build()
                change.yield(.restarted(microphone: isListening ? Self.microphoneName : nil))
            } catch {
                change.yield(.failed)
            }
        }
    }
}
