import FluidAudio
import Foundation
import SamanthaCore
import SamanthaSpeech

enum KokoroBench {
    static let voices = ["af_aoede", "bm_lewis", "bm_george"]

    static func run(_ options: Options) async throws {
        let count = options.int("count", 500)
        let name = options.string("version", "v3")
        guard let version = KokoroAneVersion(rawValue: name) else { throw BenchError("Unknown version \(name)") }
        // As the app does it: a long sentence is spoken in pieces. `--split off` gives Kokoro the whole sentence.
        let split = options.string("split", "on") == "on"

        let start = ContinuousClock.now
        let manager = try await ModelStore.loadKokoro(version: version, voices: Set(voices))
        print(String(format: "Kokoro %@ loaded in %.1f s", name, start.millisecondsToNow / 1_000))
        for voice in voices { _ = try await firstAudio(manager, ["Hello, this is a warm up sentence."], voice) }

        var first = Timings()
        var late: [(characters: Int, milliseconds: Double)] = []
        var audioSeconds = 0.0, workSeconds = 0.0
        var silent = 0
        for (index, sentence) in Sentences.all.prefix(count).enumerated() {
            let voice = voices[index % voices.count]
            let pieces = split ? SpokenPieces.split(sentence) : [sentence]
            let result = try await firstAudio(manager, pieces, voice)
            first.add(result.milliseconds)
            if result.milliseconds > 250 { late.append((pieces[0].count, result.milliseconds)) }
            audioSeconds += result.seconds
            workSeconds += result.total / 1_000
            if result.peak < 0.05 || result.seconds < 0.5 { silent += 1 }
            if (index + 1) % 100 == 0 { print("  \(index + 1) sentences, \(first.summary)") }
        }
        print(String(format: "%.0f s of speech made in %.0f s", audioSeconds, workSeconds))
        print("Over 250 ms, by length of the first piece: " + [0..<40, 40..<60, 60..<81, 81..<10_000].map { range in
            "\(range.lowerBound)+ characters \(late.count { range.contains($0.characters) })"
        }.joined(separator: ", "))
        report("Kokoro \(name), \(count) sentences without a crash", true, "3 voices loaded")
        report("Kokoro \(name), no silent or empty audio", silent == 0, "\(silent) bad")
        report("Kokoro \(name), first audio under 250 ms", first.slowCase < 250, first.summary)
    }

    private static func firstAudio(
        _ manager: KokoroAneManager, _ pieces: [String], _ voice: String
    ) async throws -> (milliseconds: Double, total: Double, seconds: Double, peak: Float) {
        let began = ContinuousClock.now
        var first: Double?
        var samples = 0
        var peak: Float = 0
        for piece in pieces {
            for try await chunk in manager.synthesizeStreaming(text: piece, voice: voice) {
                if first == nil { first = began.millisecondsToNow }
                samples += chunk.samples.count
                peak = max(peak, chunk.samples.reduce(0) { max($0, abs($1)) })
            }
        }
        guard let first else { throw BenchError("No audio for: \(pieces.joined(separator: " "))") }
        return (first, began.millisecondsToNow, Double(samples) / 24_000, peak)
    }
}
