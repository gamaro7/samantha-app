import Foundation
import SamanthaCore
import SamanthaTesting

enum WatchTraceBench {
    typealias Kind = WatchTrace.Kind

    static let writerRules: [WatchRule] = [
        .quiet(3), .quiet(5), .quiet(10), .quiet(20), .quietIdle(3), .quietIdle(5), .quietIdle(10), .quietIdle(20), .signAware(3, otherwise: 45),
        .signAware(5, otherwise: 60), .capped(3, after: 45),
    ]
    static let playerRules = WatchRule.Player.allCases.map(WatchRule.player)
    static let wordRules: [WatchRule] = [.words(settled: false), .words(settled: true)]
    static let rules = writerRules + playerRules + wordRules
    static let readings: [WatchReading] = [
        .every(1), .every(2), .every(5), .told(lost: 0, net: nil), .told(lost: 0.2, net: nil), .told(lost: 1, net: nil), .told(lost: 0.2, net: 10),
        .told(lost: 1, net: 10),
    ]
    static let working: [Kind] = [.writer, .stamp, .frozen]

    static func run(_ options: Options) async throws {
        let runs = options.int("runs", 1_000), seed = UInt64(options.int("seed", 1)), recorded = options.string("recorded", "")
        let started = ContinuousClock.now
        let all: [WatchMatrix.Key: WatchTally]
        if recorded.isEmpty {
            all = await WatchMatrix.run(kinds: Kind.allCases, runs: runs, seed: seed, rules: rules, readings: readings)
            print("\(runs) runs of each of \(Kind.allCases.count) kinds, seed \(seed), replayed through \(rules.count) rules and \(readings.count) ways of reading")
            print(WatchTrace.assumptions.joined(separator: "\n"))
        } else {
            let traces = try JSONDecoder().decode([WatchTrace].self, from: Data(contentsOf: URL(filePath: recorded)))
            all = WatchMatrix.replay(traces, rules: rules, readings: readings)
            print("\(traces.count) recorded windows from \(recorded): \(Dictionary(grouping: traces, by: \.kind).map { "\($0.value.count) \($0.key)" }.sorted().joined(separator: ", "))")
        }
        print(String(format: "Took %.1f s\n", started.millisecondsToNow / 1_000))
        show(all, everything: options.string("show", "") == "all")
    }

    static func show(_ all: [WatchMatrix.Key: WatchTally], everything: Bool) {
        let kinds = Set(all.keys.map(\.kind))
        func tally(_ chosen: [Kind], _ rule: WatchRule, _ reading: WatchReading, app: String? = nil) -> WatchTally {
            all.filter { chosen.contains($0.key.kind) && $0.key.rule == rule && $0.key.reading == reading && (app == nil || $0.key.app == app) }.values
                .reduce(into: WatchTally()) { $0.merge($1) }
        }
        let header = ["", "right", "typical", "slow", "worst", "false", "missed", "other", "reads/min", "false finishes"]

        if !kinds.isDisjoint(with: working) {
            print("Working apps (\(working.map(\.rawValue).joined(separator: ", "))), read every 2 s. Delays are from the true finish")
            table([header] + writerRules.map { row($0.description, tally(working, $0, .every(2))) })
            let apps = Set(all.keys.filter { working.contains($0.kind) }.map(\.app)).sorted()
            for rule in [WatchRule.quiet(20), .quietIdle(5), .signAware(3, otherwise: 45)] {
                print("\(rule), by kind of app and by variant, read every 2 s")
                table([header] + apps.map { row("app with \($0)", tally(working, rule, .every(2), app: $0)) } + working.map { row($0.about, tally([$0], rule, .every(2))) })
            }
        }
        if kinds.contains(.writer) {
            for rule in [WatchRule.quietIdle(5), .signAware(3, otherwise: 45)] {
                print("How to read, \(rule), working apps")
                table([header] + readings.map { row($0.description, tally(working, rule, $0)) })
            }
        }
        let others: [Kind] = [.asks, .closed, .quits].filter(kinds.contains)
        if !others.isEmpty {
            for kind in others {
                print("\(kind.about): noticed as \(kind == .asks ? "a question" : "gone"), by each way of reading, rule \(WatchRule.signAware(3, otherwise: 45))")
                table([header] + readings.map { row($0.description, tally([kind], .signAware(3, otherwise: 45), $0)) })
            }
            print("False finishes before a question, a close or a quit, read every 2 s")
            table([["", "asks", "closed", "quits"]] + writerRules.map { rule in [rule.description] + others.map { "\(tally([$0], rule, .every(2)).falseFinishes)" } })
        }
        let videos: [Kind] = [.ended, .autoplay, .paused].filter(kinds.contains)
        if !videos.isEmpty {
            for kind in videos {
                print("\(kind.about), read every 2 s")
                table([header] + (playerRules + [.quiet(5), .quietIdle(5), .signAware(3, otherwise: 45)]).map { row($0.description, tally([kind], $0, .every(2))) })
            }
            print("Videos, \(WatchRule.player(.all)), by each way of reading")
            table([header] + readings.map { row($0.description, tally(videos, .player(.all), $0)) })
        }
        if kinds.contains(.words) {
            print("\(Kind.words.about): “tests pass”. Half the runs say it once mid-answer first, which must not count")
            table([header] + readings.prefix(3).flatMap { reading in wordRules.map { row("\($0), \(reading)", tally([.words], $0, reading)) } })
        }
        let breaking = Kind.breaking.filter(kinds.contains)
        if !breaking.isEmpty {
            print("Variants built to break the rules, read every 2 s: false finishes / missed")
            table([[""] + breaking.map(\.rawValue)] + rules.map { rule in
                [rule.description] + breaking.map { kind in
                    let found = tally([kind], rule, .every(2))
                    return "\(found.falseFinishes) / \(found.missed)"
                }
            })
            for kind in breaking {
                print("\(kind.rawValue): \(kind.about), every rule, read every 2 s")
                table([header] + rules.map { row($0.description, tally([kind], $0, .every(2))) })
            }
        }
        guard everything else { return }
        print("Every kind, rule and way of reading")
        let lines = all.sorted {
            ($0.key.kind.rawValue, $0.key.app, $0.key.rule.description, $0.key.reading.description) < ($1.key.kind.rawValue, $1.key.app, $1.key.rule.description, $1.key.reading.description)
        }
        table([header] + lines.map { row("\($0.key.kind), \($0.key.app), \($0.key.rule), \($0.key.reading)", $0.value) })
    }

    static func row(_ name: String, _ tally: WatchTally) -> [String] {
        let delays = Timings(tally.delays)
        let causes = tally.causes.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: "; ")
        return [
            name, "\(tally.right)/\(tally.runs)", seconds(delays.typical), seconds(delays.slowCase), seconds(delays.worst), "\(tally.falseFinishes)", "\(tally.missed)",
            "\(tally.wrong)", String(format: "%.1f", tally.readsPerMinute), causes,
        ]
    }

    static func seconds(_ value: Double) -> String { value.isNaN ? "–" : String(format: "%.1f s", value) }

    static func table(_ rows: [[String]]) {
        let widths = rows.reduce(into: [Int]()) { widths, row in
            for (index, cell) in row.enumerated() {
                if index < widths.count { widths[index] = max(widths[index], cell.count) } else { widths.append(cell.count) }
            }
        }
        for row in rows {
            let cells = row.enumerated().map { index, cell in
                let pad = String(repeating: " ", count: widths[index] - cell.count)
                return index == 0 || index == row.count - 1 ? cell + pad : pad + cell
            }
            print("  " + cells.joined(separator: "  ").trimmingCharacters(in: .whitespaces))
        }
        print("")
    }
}
