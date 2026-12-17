import AVFoundation
import Foundation

/// Public-domain read speech from openslr.org/12, unpacked in `models-local/librispeech`.
enum LibriSpeech {
    struct Clip {
        let url: URL
        let text: String
        let seconds: Double
    }

    static var root: URL { URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "models-local/librispeech/LibriSpeech") }

    /// Every clip of a set, in a fixed order.
    static func clips(_ set: String) throws -> [Clip] {
        let folder = root.appending(path: set)
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else {
            throw BenchError("LibriSpeech \(set) is missing")
        }
        var texts: [String: String] = [:]
        var audio: [URL] = []
        for case let url as URL in files {
            if url.lastPathComponent.hasSuffix(".trans.txt") {
                for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
                    guard let space = line.firstIndex(of: " ") else { continue }
                    texts[String(line[..<space])] = String(line[line.index(after: space)...])
                }
            } else if url.pathExtension == "flac" {
                audio.append(url)
            }
        }
        let clips = try audio.sorted { $0.lastPathComponent < $1.lastPathComponent }.map { url in
            let file = try AVAudioFile(forReading: url)
            return Clip(
                url: url, text: texts[url.deletingPathExtension().lastPathComponent] ?? "",
                seconds: Double(file.length) / file.processingFormat.sampleRate)
        }
        guard !clips.isEmpty else { throw BenchError("LibriSpeech \(set) is missing") }
        return clips
    }

    /// 16 kHz mono samples. LibriSpeech is already in that format.
    static func samples(_ clip: Clip) throws -> [Float] {
        let file = try AVAudioFile(forReading: clip.url, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard file.processingFormat.sampleRate == 16_000, file.processingFormat.channelCount == 1,
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
        else { throw BenchError("Unexpected audio format in \(clip.url.lastPathComponent)") }
        try file.read(into: buffer)
        return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
    }
}
