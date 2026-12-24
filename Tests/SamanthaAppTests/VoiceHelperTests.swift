import Foundation
import Testing

@testable import SamanthaSpeech

@Suite struct VoiceHelperTests {
    private struct Folder: ~Copyable {
        let url = FileManager.default.temporaryDirectory.appending(path: "samantha voice \(UUID().uuidString)", directoryHint: .isDirectory)
        init() { try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
        deinit { try? FileManager.default.removeItem(at: url) }

        func program(_ body: String) throws -> URL {
            let file = url.appending(path: "voice")
            try ("#!/bin/sh\n" + body).write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path(percentEncoded: false))
            return file
        }
    }

    private static let ready = #"printf '\000\000\000\000\000\000\000\000'"#

    private static let answer = #"""
        while read -r line; do
          id=$(echo "$line" | sed -E 's/.*"id":([0-9]+).*/\1/')
          o=$(printf '%03o' "$id")
          printf "\\$o\\000\\000\\000\\001\\000\\000\\000\\000\\000\\000\\077\\$o\\000\\000\\000\\000\\000\\000\\000"
        done
        """#

    private func collect(_ helper: VoiceHelper) async throws -> [Float] {
        var samples: [Float] = []
        for try await piece in helper.speak("Hello.", voice: "af_aoede") { samples += piece }
        return samples
    }

    @Test func framesSurviveBeingSplitAtAnyByte() {
        let frames = [
            VoiceWire.Frame(id: 0, count: 0), .init(id: 7, count: 3, samples: [0.5, -1, 0.25]), .init(id: 7, count: 0), .failed(9, ""), .failed(8, "Kokoro’s model is missing"),
        ]
        let data = frames.map(VoiceWire.encode).reduce(Data(), +)
        for cut in 0...data.count {
            var reader = VoiceWire.Reader()
            #expect(reader.add(data.prefix(cut)) + reader.add(data.dropFirst(cut)) == frames)
        }
    }

    @Test func sentencesComeBackAsSound() async throws {
        let folder = Folder()
        let helper = try await VoiceHelper.start(voices: ["af_aoede"], program: folder.program(Self.ready + "\n" + Self.answer))
        #expect(try await collect(helper) == [0.5])
        #expect(try await collect(helper) == [0.5])
    }

    @Test func aCrashedHelperRestartsAndASentenceAskedMeanwhileWaitsForIt() async throws {
        let folder = Folder()
        let program = try folder.program(#"""
            runs=$(cat "$0.runs" 2>/dev/null || echo 0)
            echo $((runs + 1)) > "$0.runs"
            """# + "\n" + Self.ready + "\n" + #"[ "$runs" = 0 ] && read -r line && exit 1"# + "\n" + Self.answer)
        let helper = try await VoiceHelper.start(voices: ["af_aoede"], program: program)
        await #expect(throws: VoiceFailure.stopped) { try await collect(helper) }
        #expect(try await collect(helper) == [0.5])
        #expect(await helper.restarts == 1)
    }

    @Test(.timeLimit(.minutes(1))) func whenManyHelpersStopAtOnceEachOneIsNoticed() async throws {
        let folder = Folder()
        let program = try folder.program(Self.ready + "\n" + "read -r line; exit 1")
        try await withThrowingTaskGroup { group in
            for _ in 0..<40 {
                group.addTask {
                    let helper = try await VoiceHelper.start(voices: ["af_aoede"], program: program)
                    await #expect(throws: VoiceFailure.stopped) { try await collect(helper) }
                }
            }
            try await group.waitForAll()
        }
    }

    @Test func aHelperThatCannotLoadAgainSaysWhyAndIsTriedAgainForTheNextSentence() async throws {
        let folder = Folder()
        let program = try folder.program(#"""
            runs=$(cat "$0.runs" 2>/dev/null || echo 0)
            echo $((runs + 1)) > "$0.runs"
            case "$runs" in 1|2) printf '\000\000\000\000\362\377\377\377No model here'; exit 3;; esac
            """# + "\n" + Self.ready + "\n" + #"[ "$runs" = 0 ] && read -r line && exit 1"# + "\n" + Self.answer)
        let helper = try await VoiceHelper.start(voices: ["af_aoede"], program: program)
        await #expect(throws: VoiceFailure.stopped) { try await collect(helper) }
        await #expect(throws: VoiceFailure("No model here")) { try await collect(helper) }
        #expect(try await collect(helper) == [0.5])
    }

    @Test func aHelperThatFailsToStartOnceIsStartedAgain() async throws {
        let folder = Folder()
        let program = try folder.program(#"""
            runs=$(cat "$0.runs" 2>/dev/null || echo 0)
            echo $((runs + 1)) > "$0.runs"
            [ "$runs" = 0 ] && exit 3
            """# + "\n" + Self.ready + "\n" + Self.answer)
        let helper = try await VoiceHelper.start(voices: ["af_aoede"], program: program)
        #expect(try await collect(helper) == [0.5])
    }

    @Test func aHelperThatNeverStartsIsReported() async throws {
        let folder = Folder()
        await #expect(throws: VoiceFailure.stopped) { try await VoiceHelper.start(voices: ["af_aoede"], program: folder.program("exit 3")) }
    }

    @Test func aHelperThatCannotLoadSaysWhy() async throws {
        let folder = Folder()
        let program = try folder.program(#"printf '\000\000\000\000\362\377\377\377No model here'; exit 3"#)
        await #expect(throws: VoiceFailure("No model here")) { try await VoiceHelper.start(voices: ["af_aoede"], program: program) }
    }

    @Test func aSentenceThatFailsCarriesKokorosError() async throws {
        let folder = Folder()
        let program = try folder.program(Self.ready + "\n" + #"""
            while read -r line; do
              id=$(echo "$line" | sed -E 's/.*"id":([0-9]+).*/\1/')
              o=$(printf '%03o' "$id")
              printf "\\$o\\000\\000\\000\\362\\377\\377\\377No model here"
            done
            """#)
        let helper = try await VoiceHelper.start(voices: ["af_aoede"], program: program)
        await #expect(throws: VoiceFailure("No model here")) { try await collect(helper) }
    }

    @Test func stoppingASentenceTellsTheHelper() async throws {
        let folder = Folder()
        let program = try folder.program(Self.ready + "\n" + #"""
            while read -r line; do
              echo "$line" >> "$0.heard"
            done
            """#)
        let helper = try await VoiceHelper.start(voices: ["af_aoede"], program: program)
        let listening = Task { try await collect(helper) }, log = program.appendingPathExtension("heard")
        func heard(_ count: Int) async throws -> [Substring] {
            var lines: [Substring] = []
            for _ in 0..<2_000 where lines.count < count {
                try await Task.sleep(for: .milliseconds(5))
                lines = ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n")
            }
            return lines
        }
        #expect(try await heard(1).count == 1)
        listening.cancel()
        #expect(try await heard(2).last?.contains(#""cancel":true"#) == true)
    }
}
