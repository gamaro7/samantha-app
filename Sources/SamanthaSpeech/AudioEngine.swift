import AVFoundation
import CoreAudio
import SamanthaCore
import Synchronization

public protocol SpeechOutput: Sendable {
    func play(_ samples: [Float], played: @escaping @Sendable () -> Void) async
    func hold(_ on: Bool) async
    func silence() async
}

public actor AudioEngine: SpeechOutput {
    public enum Failure: Error { case noMicrophone, noPermission, left, refused(OSStatus) }

    public struct Chosen: Equatable, Sendable {
        public var microphone: String?, speaker: String?

        public init(microphone: String? = nil, speaker: String? = nil) { (self.microphone, self.speaker) = (microphone, speaker) }

        public subscript(use: SoundUse) -> String? { use == .microphone ? microphone : speaker }
    }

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
        case devices(SoundDevices)
    }

    private static let echoCancelled = Atomic(false)
    static var hasCancelledEcho: Bool { echoCancelled.load(ordering: .relaxed) }
    static let listeningRate = 16_000.0
    private static let longestSilence = 5

    public nonisolated let frames: AsyncStream<Frame>
    public nonisolated let changes: AsyncStream<Change>
    private let frame: AsyncStream<Frame>.Continuation
    private let change: AsyncStream<Change>.Continuation

    private let echoCanceller = AVAudioEngine()
    private var engine = AVAudioEngine(), ears = AVAudioEngine()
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
    private var chosen = Chosen()
    private var used: [SoundUse: AudioObject] = [:]
    private var usedFormat: AVAudioFormat?
    private var known: SoundDevices?
    private var isWatching = false
    private var wordsEnd = ContinuousClock.now
    private let keeper = DeviceKeeper()
    private var restart: Task<Void, Never>?
    private var observers: [any NSObjectProtocol] = []

    public init() {
        (frames, frame) = AsyncStream.makeStream()
        (changes, change) = AsyncStream.makeStream()
    }

    public static var isMicrophoneAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    public static func askForMicrophone() async -> Bool { await AVCaptureDevice.requestAccess(for: .audio) }

    public var inputDescription: String {
        let format = microphoneFormat
        return "\(microphoneName ?? "none"), \(Int(format?.sampleRate ?? 0)) Hz, \(format?.channelCount ?? 0) channels"
    }

    private var microphoneFormat: AVAudioFormat? {
        let input = ears.inputNode
        if cancelsEcho { return input.outputFormat(forBus: 0) }
        return AVAudioFormat(standardFormatWithSampleRate: input.inputFormat(forBus: 0).sampleRate, channels: 1)
    }

    public var microphoneName: String? { (used[.microphone] ?? find(.microphone))?.name }

    public func start(listening: Bool, on chosen: Chosen = Chosen(), cancelEcho: Bool = true) throws {
        (isListening, self.chosen, wantsEchoCancelled) = (listening, chosen, cancelEcho)
        try open()
        watch()
        isOn = true
    }

    public func stop() {
        isOn = false
        tearDown()
    }

    public func play(_ samples: [Float], played: @escaping @Sendable () -> Void) {
        guard !samples.isEmpty, isOn, !isBroken else { return played() }
        let round = round
        guard used[.speaker] != nil else {
            wordsEnd = max(wordsEnd, .now) + .seconds(Double(samples.count) / KokoroVoice.sampleRate)
            Task { [wordsEnd] in
                try? await Task.sleep(until: wordsEnd)
                if round == self.round { played() }
            }
            return
        }
        guard engine.isRunning else { return }
        player.scheduleBuffer(.mono(samples, voiceFormat), completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { if await self?.hasPlayed(round) == true { played() } }
        }
        if !isHeld, !player.isPlaying { player.play() }
    }

    private func hasPlayed(_ round: Int) -> Bool { round == self.round && engine.isRunning }

    public func hold(_ on: Bool) {
        isHeld = on
        guard used[.speaker] != nil, engine.isRunning else { return }
        if on { player.pause() } else { player.play() }
    }

    public func silence() {
        isHeld = false
        (round, wordsEnd) = (round + 1, .now)
        player.stop()
    }

    private var engines: [AVAudioEngine] {
        if cancelsEcho { return [engine] }
        return (isListening ? [ears] : []) + (used[.speaker] == nil ? [] : [engine])
    }

    private var isRunning: Bool { engines.allSatisfy(\.isRunning) }
    private var hasNewFormat: Bool { isListening && microphoneFormat != usedFormat }

    private func tearDown() {
        reader?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        round += 1
        keeper.letGo()
        player.stop()
        for engine in Set([engine, ears]) { engine.stop() }
        for node in [player, sink] { if let node { node.engine?.detach(node) } }
    }

    private func find(_ use: SoundUse) -> AudioObject? {
        guard let uid = chosen[use] else { return .macs(use) }
        return AudioObject.connected.first { $0.uid == uid }
    }

    private var wanted: [SoundUse: AudioObject] { SoundUse.allCases.reduce(into: [:]) { $0[$1] = find($1) } }

    private func open() throws {
        cancelsEcho = wantsEchoCancelled && isListening && find(.speaker) != nil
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
        (engine, ears) = cancelsEcho ? (echoCanceller, echoCanceller) : (AVAudioEngine(), AVAudioEngine())
        (player, sink, used) = (AVAudioPlayerNode(), nil, wanted)
        if isListening { try prepareMicrophone() }
        try useDevices()
        let heard = isListening ? try connectMicrophone() : nil
        if used[.speaker] != nil {
            engine.attach(player)
            if cancelsEcho { engine.connect(engine.mainMixerNode, to: engine.outputNode, format: heard) }
            engine.connect(player, to: engine.mainMixerNode, format: voiceFormat)
        }
        for engine in engines {
            engine.prepare()
            try engine.start()
        }
        isBroken = false
        observers = engines.map { engine in
            NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil) { [weak self] _ in
                Task { await self?.devicesMayHaveChanged() }
            }
        }
    }

    private func prepareMicrophone() throws {
        guard Self.isMicrophoneAllowed else { throw Failure.noPermission }
        guard used[.microphone] != nil else { throw Failure.noMicrophone }
        guard cancelsEcho, !ears.inputNode.isVoiceProcessingEnabled else { return }
        try ears.inputNode.setVoiceProcessingEnabled(true)
        Self.echoCancelled.store(true, ordering: .relaxed)
        ears.inputNode.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
    }

    private func useDevices() throws {
        var kept: [DeviceKeeper.Place] = []
        for use in SoundUse.allCases where cancelsEcho || chosen[use] != nil && (isListening || use == .speaker) {
            guard let device = used[use], let unit = use == .microphone ? ears.inputNode.audioUnit : engine.outputNode.audioUnit else { continue }
            let place = DeviceKeeper.Place(unit: unit, bus: cancelsEcho && use == .microphone ? 1 : 0, device: device)
            if chosen[use] != nil || unit.device(onBus: place.bus) != device { try unit.use(device, onBus: place.bus) }
            if chosen[use] != nil { kept.append(place) }
        }
        try keeper.keep(kept)
    }

    private func connectMicrophone() throws -> AVAudioFormat {
        usedFormat = microphoneFormat
        guard let format = usedFormat, format.sampleRate > 0, format.channelCount > 0 else { throw Failure.noMicrophone }

        let ring = RingBuffer(capacity: Int(format.sampleRate)), sink = ring.makeSink()
        self.sink = sink
        ears.attach(sink)
        ears.connect(ears.inputNode, to: sink, format: format)

        let rate = format.sampleRate, name = microphoneName ?? ""
        reader = Task.detached(priority: .high) { [frame, change, keeper] in
            let resampler = Resampler(from: rate, to: Self.listeningRate)
            var watch = SilenceWatch(limit: Int(Self.listeningRate) * Self.longestSilence)
            var waiting: [Float] = []
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16), tolerance: .milliseconds(4))
                let heard = ring.read()
                guard !keeper.hasLeft else { return }
                waiting += (try? resampler.convert(heard)) ?? []
                let now = ContinuousClock.now
                while waiting.count >= VoiceDetector.frameSamples {
                    let samples = Array(waiting.prefix(VoiceDetector.frameSamples))
                    waiting.removeFirst(VoiceDetector.frameSamples)
                    frame.yield(Frame(samples: samples, heard: now - .seconds(Double(waiting.count) / Self.listeningRate)))
                    if watch.changes(with: samples) { change.yield(watch.isSilent ? .silent(microphone: name) : .sounds) }
                }
            }
        }
        return format
    }

    public func watch() {
        guard !isWatching else { return }
        isWatching = true
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice] {
            var address = AudioObject.address(selector, kAudioObjectPropertyScopeGlobal)
            AudioObjectAddPropertyListenerBlock(AudioObject.system.id, &address, nil) { [weak self, keeper] _, _ in
                keeper.lookAtDevices()
                Task { await self?.devicesMayHaveChanged() }
            }
        }
        Task { [weak self, keeper] in for await _ in keeper.leaving { await self?.devicesMayHaveChanged() } }
    }

    private func devicesMayHaveChanged() {
        restart?.cancel()
        restart = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let now = SoundDevices.now
            if now != known { change.yield(.devices(now)) }
            known = now
            guard isOn, !isRunning || hasNewFormat || keeper.hasLeft || used != wanted else { return }
            do {
                try open()
                change.yield(.restarted(microphone: isListening ? microphoneName : nil))
            } catch {
                change.yield(.failed)
            }
        }
    }
}
