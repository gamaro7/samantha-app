import AVFoundation
import CoreAudio
import SamanthaCore

public protocol SpeechOutput: Sendable {
    func play(_ samples: [Float], played: @escaping @Sendable () -> Void) async
    func hold(_ on: Bool) async
    func silence() async
}

public actor AudioEngine: SpeechOutput {
    public enum Failure: Error { case noMicrophone, noPermission, refused(OSStatus) }

    public struct Frame: Sendable {
        public let samples: [Float]
        public let heard: ContinuousClock.Instant

        public init(samples: [Float], heard: ContinuousClock.Instant) { (self.samples, self.heard) = (samples, heard) }

        public var level: Float {
            let power = samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))
            return min(max((10 * log10(power + 1e-9) + 55) / 40, 0), 1)
        }
    }

    public enum Change: Equatable, Sendable {
        case restarted(microphone: String?)
        case failed
        case silent(microphone: String)
        case sounds
    }

    static let listeningRate = 16_000.0
    private static let longestSilence = 5

    public nonisolated let frames: AsyncStream<Frame>
    public nonisolated let changes: AsyncStream<Change>
    private let frame: AsyncStream<Frame>.Continuation
    private let change: AsyncStream<Change>.Continuation

    private let echoCanceller = AVAudioEngine()
    private var engine = AVAudioEngine()
    private var player = AVAudioPlayerNode(), sink: AVAudioSinkNode?
    private let voiceFormat = AVAudioFormat(standardFormatWithSampleRate: KokoroVoice.sampleRate, channels: 1)!
    private var reader: Task<Void, Never>?
    private var isOn = false
    private var isHeld = false
    private var isBroken = false
    private var isListening = false
    private var round = 0
    private var wantsEchoCancelled = true
    public private(set) var cancelsEcho = true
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

    public func start(listening: Bool, cancelEcho: Bool = true) throws {
        (isListening, wantsEchoCancelled) = (listening, cancelEcho)
        try open()
        if !isOn { watchDevices() }
        isOn = true
    }

    public func stop() {
        isOn = false
        tearDown()
    }

    public func play(_ samples: [Float], played: @escaping @Sendable () -> Void) {
        guard !samples.isEmpty, isOn, !isBroken else { return played() }
        guard engine.isRunning else { return }
        let round = round
        player.scheduleBuffer(.mono(samples, voiceFormat), completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { if await self?.hasPlayed(round) == true { played() } }
        }
        if !isHeld, !player.isPlaying { player.play() }
    }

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

    private func tearDown() {
        reader?.cancel()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        round += 1
        player.stop()
        engine.stop()
        for node in [player, sink] { if let node { node.engine?.detach(node) } }
    }

    private func open() throws {
        cancelsEcho = wantsEchoCancelled && isListening
        do {
            try build()
        } catch where cancelsEcho {
            cancelsEcho = false
            try build()
        }
    }

    private func build() throws {
        tearDown()
        isBroken = true
        (engine, player, sink) = (cancelsEcho ? echoCanceller : AVAudioEngine(), AVAudioPlayerNode(), nil)
        devices = Self.defaultDevices
        engine.attach(player)
        if isListening {
            let heard = try connectMicrophone()
            if cancelsEcho { engine.connect(engine.mainMixerNode, to: engine.outputNode, format: heard) }
        }
        engine.connect(player, to: engine.mainMixerNode, format: voiceFormat)
        engine.prepare()
        try engine.start()
        isBroken = false
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
            Task { await self?.devicesMayHaveChanged() }
        }
    }

    private func connectMicrophone() throws -> AVAudioFormat {
        guard Self.isMicrophoneAllowed else { throw Failure.noPermission }
        let input = engine.inputNode
        if cancelsEcho {
            if !input.isVoiceProcessingEnabled { try input.setVoiceProcessingEnabled(true) }
            input.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
            for (device, bus) in zip(devices, [1, 0] as [AudioUnitElement]) { try input.audioUnit?.use(device, onBus: bus) }
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw Failure.noMicrophone }

        let ring = RingBuffer(capacity: Int(format.sampleRate))
        let sink = AVAudioSinkNode { _, frames, list in
            guard let data = list.pointee.mBuffers.mData else { return noErr }
            ring.write(data.assumingMemoryBound(to: Float.self), count: Int(frames))
            return noErr
        }
        self.sink = sink
        engine.attach(sink)
        engine.connect(input, to: sink, format: format)

        let rate = format.sampleRate
        reader = Task.detached(priority: .high) { [frame, change] in
            let resampler = Resampler(from: rate, to: Self.listeningRate)
            var watch = SilenceWatch(limit: Int(Self.listeningRate) * Self.longestSilence)
            var waiting: [Float] = []
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16), tolerance: .milliseconds(4))
                waiting += (try? resampler.convert(ring.read())) ?? []
                let now = ContinuousClock.now
                while waiting.count >= VoiceDetector.frameSamples {
                    let samples = Array(waiting.prefix(VoiceDetector.frameSamples))
                    waiting.removeFirst(VoiceDetector.frameSamples)
                    frame.yield(Frame(samples: samples, heard: now - .seconds(Double(waiting.count) / Self.listeningRate)))
                    if watch.changes(with: samples) { change.yield(watch.isSilent ? .silent(microphone: Self.microphoneName ?? "") : .sounds) }
                }
            }
        }
        return format
    }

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

    private func devicesMayHaveChanged() {
        restart?.cancel()
        restart = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, isOn, !engine.isRunning || devices != Self.defaultDevices else { return }
            do {
                try open()
                change.yield(.restarted(microphone: isListening ? Self.microphoneName : nil))
            } catch {
                change.yield(.failed)
            }
        }
    }
}

extension AudioUnit {
    fileprivate func use(_ device: AudioDeviceID, onBus bus: AudioUnitElement) throws {
        var now = AudioDeviceID(), wanted = device, size = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioUnitGetProperty(self, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, bus, &now, &size)
        guard now != wanted else { return }
        let status = AudioUnitSetProperty(self, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, bus, &wanted, size)
        guard status == noErr else { throw AudioEngine.Failure.refused(status) }
    }
}
