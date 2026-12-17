import FluidAudio
import Foundation
import SamanthaCore
import SamanthaSpeech

enum ParakeetBench {
    static func run(_ options: Options) async throws {
        let runs = options.int("runs", 200)
        let units = options.string("units", "ane")
        let clips = try LibriSpeech.clips("dev-clean").filter { (2.0...5.0).contains($0.seconds) }
        guard clips.count >= runs else { throw BenchError("Only \(clips.count) clips of 2 to 5 s") }
        // Spread over the whole set, so many speakers are heard.
        let step = clips.count / runs
        let chosen = (0..<runs).map { clips[$0 * step] }

        let start = ContinuousClock.now
        let manager = try await ModelStore.loadParakeet(encoder: units == "gpu" ? .cpuAndGPU : .cpuAndNeuralEngine)
        print(String(format: "Parakeet on %@ loaded in %.1f s", units, start.millisecondsToNow / 1_000))

        let layers = await manager.decoderLayerCount
        for clip in chosen.prefix(5) {
            var state = TdtDecoderState.make(decoderLayers: layers)
            _ = try await manager.transcribe(LibriSpeech.samples(clip), decoderState: &state)
        }

        var timings = Timings()
        var errors = 0, words = 0
        for clip in chosen {
            let samples = try LibriSpeech.samples(clip)
            var state = TdtDecoderState.make(decoderLayers: layers)
            let began = ContinuousClock.now
            let result = try await manager.transcribe(samples, decoderState: &state)
            timings.add(began.millisecondsToNow)
            let expected = Words.normalized(clip.text)
            errors += Words.errors(expected: expected, heard: Words.normalized(result.text))
            words += expected.count
        }
        print(String(format: "Word errors: %.1f%% of %d words", Double(errors) / Double(words) * 100, words))
        report("Parakeet final pass (\(units)), 95% under 120 ms", timings.slowCase < 120, timings.summary)
    }
}
