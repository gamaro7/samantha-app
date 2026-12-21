import Foundation
import SamanthaCore

@MainActor
enum SearchBench {
    static func run(_ options: Options) async throws {
        let file = options.string("record", "")
        guard !file.isEmpty else { throw BenchError("Say where to keep the recording: --record FILE") }
        try EndToEnd.needAccessibility()
        try EndToEnd.needScreenRecording()
        try EndToEnd.needSamanthaQuit()
        let traces = try await SearchRecorder.record(options)
        try JSONEncoder().encode(traces).write(to: URL(filePath: file))
    }

    static func replay(_ options: Options) throws {
        let traces = try options.string("replay", "").split(separator: ",").flatMap { try JSONDecoder().decode([SearchTrace].self, from: Data(contentsOf: URL(filePath: String($0)))) }
        guard !traces.isEmpty else { throw BenchError("There is nothing in the recording") }
        let ways: [(name: String, stop: (SearchTrace) -> (at: Double, verdict: Readiness.Verdict))] = [
            ("no wait", { _ in (0, .ready) }), ("a fixed 1.5 s", { _ in (1_500, .ready) }), ("a fixed 4 s", { _ in (4_000, .ready) }),
            ("changed, then still", { ($0.stillAfterChange, .ready) }), ("until the app says loaded", { ($0.loadedAt, .ready) }), ("her way", { $0.settled }),
        ]
        for (name, stop) in ways {
            var waits: [Double] = [], right = 0, known = 0
            for trace in traces {
                let (at, verdict) = stop(trace), isRight = trace.isRight(at, verdict)
                if isRight { right += 1 } else if verdict != .ready { known += 1 }
                if isRight, let ready = trace.readyAt { waits.append(at - ready) }
                guard name == "her way" else { continue }
                print(
                    "  \(isRight ? "ok   " : "early") \(trace.name)\(trace.isKeptOut ? " (kept out)" : ""): results at \(trace.readyAt.map { "\(Int($0)) ms" } ?? "no time"), went on at \(Int(at)) ms, \(verdict)"
                )
            }
            waits.sort()
            print(
                "\(name): \(right) of \(traces.count) right, \(known) early but told so, then \(Int(waits.isEmpty ? 0 : waits[waits.count / 2])) ms longer than needed typically, \(Int(waits.last ?? 0)) ms at most")
        }
    }
}

extension SearchTrace {
    var readyAt: Double? {
        guard !hangs else { return nil }
        guard let index = looks.lastIndex(where: { $0.toEnd > 0.15 }) else { return 0 }
        return index + 1 < looks.count ? looks[index + 1].at : nil
    }

    var live: String {
        let at = wentOnAt ?? 0, isRight = isRight(at, told == nil ? .ready : .unchanged)
        return "  \(isRight ? "ok   " : told == nil ? "early" : "told ") \(name): results at \(readyAt.map { "\(Int($0)) ms" } ?? "no time"), went on at \(Int(at)) ms\(told.map { ", told: \($0)" } ?? "")"
    }

    private var length: Double { looks.last?.at ?? 0 }

    var stillAfterChange: Double {
        var movedAt = 0.0
        for look in looks {
            if look.fromLast > 0.004 || look.fromBefore < 0.015 { movedAt = look.at }
            if look.at - movedAt >= 300 { return look.at }
        }
        return length
    }

    var loadedAt: Double { reads.first { $0.isLoading == false && $0.new > 4 }.map { $0.at + $0.took } ?? length }

    var settled: (at: Double, verdict: Readiness.Verdict) {
        var readiness = Readiness(.sure)
        for look in looks {
            let read = reads.last { $0.at + $0.took <= look.at }
            let verdict = readiness.judge(
                .init(at: look.at, fromBefore: look.fromBefore, fromLast: look.fromLast, flatness: look.flat), hasNewText: { (read?.new ?? 0) >= Readiness.newText },
                isLoading: { sight in
                    guard let read else { return false }
                    return read.isLoading == true || sight.hasChanged && isPage && read.isLoading == nil || sight.isBlank && read.bars > 0
                })
            if verdict != .wait { return (look.at, verdict) }
        }
        return (length, .wait)
    }

    func isRight(_ at: Double, _ verdict: Readiness.Verdict) -> Bool {
        guard let readyAt else { return verdict != .ready }
        if let read = reads.last(where: { $0.at + $0.took <= at }), read.new >= 10, read.toEnd >= 0.85 { return true }
        return at >= readyAt - 150 && looks.last { $0.at <= at }?.toEnd ?? 1 <= 0.25
    }
}
