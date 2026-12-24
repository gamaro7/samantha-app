import Accelerate
import AVFoundation
import CoreAudio
import SamanthaSpeech
import os

final class PretendRoom: Sendable {
    private struct Air {
        var waiting: [Float] = []
        var echo: [Float] = []
        var entered: [Float] = []
        var played: [Float] = []
        let noise: Float

        mutating func next(_ count: Int) -> [Float] {
            var sound = (0..<count).map { _ in Float.random(in: -noise...noise) }
            for i in 0..<min(count, waiting.count) { sound[i] += waiting[i] }
            waiting.removeFirst(min(count, waiting.count))
            guard echo.count >= count else { return sound }
            for i in 0..<count { sound[i] += echo[i] }
            echo.removeFirst(count)
            return sound
        }
    }

    static let rate = 48_000.0
    private static let echoLevel: Float = 0.25
    private let air: OSAllocatedUnfairLock<Air>
    private let users: [DeviceUser], delay: [Float]

    init(_ chosen: ChosenDevices, echoAfter milliseconds: Int, noise: Float) throws {
        let air = OSAllocatedUnfairLock(initialState: Air(noise: noise))
        self.air = air
        for device in [chosen.microphone, chosen.speaker] where device.value(kAudioDevicePropertyNominalSampleRate, or: 0.0) != Self.rate {
            throw BenchError("\(device.name) doesn't run at \(Int(Self.rate)) Hz")
        }
        delay = [Float](repeating: 0, count: milliseconds * Int(Self.rate) / 1_000)
        users = try [
            DeviceUser(chosen.microphone) { input, count in
                air.withLock { air in
                    air.entered += input
                    return air.next(count)
                }
            },
            DeviceUser(chosen.speaker) { input, _ in
                air.withLock { $0.played += input }
                return []
            },
        ]
    }

    func say(_ samples: [Float]) { air.withLock { $0.waiting += samples } }

    func echo(_ samples: [Float]) {
        air.withLock { air in
            if air.echo.isEmpty { air.echo = delay }
            air.echo += samples.map { $0 * Self.echoLevel }
        }
    }

    func take() -> (entered: [Float], played: [Float]) {
        air.withLock { air in
            defer { (air.entered, air.played) = ([], []) }
            return (air.entered, air.played)
        }
    }

    func stop() { users.forEach { $0.stop() } }

    static func givesBack(_ device: AudioObject) async throws -> Bool {
        let sound = OSAllocatedUnfairLock(initialState: [Float]())
        let user = try DeviceUser(device) { input, count in
            sound.withLock { $0 += input }
            return (0..<count).map { _ in Float.random(in: -0.1...0.1) }
        }
        try await Task.sleep(for: .milliseconds(400))
        user.stop()
        return Sound.level(sound.withLock { $0 }.suffix(4_800)) > -60
    }
}

final class DeviceUser: @unchecked Sendable {
    private let device: AudioObject
    private var procedure: AudioDeviceIOProcID?

    init(_ device: AudioObject, _ use: @escaping @Sendable (_ input: [Float], _ count: Int) -> [Float]) throws {
        self.device = device
        try check(AudioDeviceCreateIOProcIDWithBlock(&procedure, device.id, nil) { _, input, _, output, _ in
            let from = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)).first, to = UnsafeMutableAudioBufferListPointer(output).first
            let sound = use(from.map { buffer in (0..<buffer.frames).map { buffer.data[$0 * Int(buffer.mNumberChannels)] } } ?? [], to?.frames ?? 0)
            guard let to else { return }
            for frame in sound.indices { for channel in 0..<Int(to.mNumberChannels) { to.data[frame * Int(to.mNumberChannels) + channel] = sound[frame] } }
        }, "opening \(device.name)")
        try check(AudioDeviceStart(device.id, procedure), "starting \(device.name)")
    }

    func stop() {
        guard let procedure else { return }
        AudioDeviceStop(device.id, procedure)
        AudioDeviceDestroyIOProcID(device.id, procedure)
    }
}

extension AudioBuffer {
    fileprivate var frames: Int { mData == nil ? 0 : Int(mDataByteSize) / MemoryLayout<Float>.size / Int(mNumberChannels) }
    fileprivate var data: UnsafeMutablePointer<Float> { mData!.assumingMemoryBound(to: Float.self) }
}

enum Sound {
    static func level(_ samples: some Collection<Float>) -> Double {
        10 * log10(Double(samples.reduce(0) { $0 + $1 * $1 }) / Double(max(samples.count, 1)) + 1e-12)
    }

    static func likeness(of sound: [Float], to original: [Float]) -> (share: Double, at: Int) {
        guard sound.count > original.count, !original.isEmpty else { return (0, 0) }
        let products = vDSP.correlate(sound, withKernel: original)
        let own = Double(vDSP.sumOfSquares(original)).squareRoot()
        var power = Double(vDSP.sumOfSquares(sound[..<original.count])), best = (share: 0.0, at: 0)
        for place in products.indices {
            if place > 0 { power += Double(sound[place + original.count - 1]) * Double(sound[place + original.count - 1]) - Double(sound[place - 1]) * Double(sound[place - 1]) }
            let share = Double(abs(products[place])) / (own * max(power, 1e-6).squareRoot())
            if share > best.share { best = (share, place) }
        }
        return best
    }
}
