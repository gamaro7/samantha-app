import Foundation
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaTesting

enum FittingBench {
    static func run(_ options: Options) async throws {
        var model = try Connections.localModel(options)
        (model.context, model.levels) = (await LocalTrial.context(of: model), await LocalTrial.levels(of: model))
        guard let context = model.context else { throw BenchError("The server doesn't say how much context \(model.name) holds") }
        let instructions = Instructions.text(for: try Stage.store().profiles[0]), screenshot = TurnInput.Screenshot(jpeg: try DrawnScreen.jpeg())
        let request = "What did I ask you first? Answer in one short sentence."
        let cases = [
            ("talk in memory", memory(of: talk), Snapshot.turn(request, on: place)),
            ("numbers in memory", memory(of: numbers), Snapshot.turn(request, on: place)),
            ("long turn", [], Snapshot.turn(request, on: place, results: (1...WorkLimits.rounds).map { table(from: $0 * 40) })),
            ("numbers in memory, long turn", memory(of: numbers), Snapshot.turn(request, on: place, results: (1...WorkLimits.rounds).map { table(from: $0 * 40) })),
        ]
        print("\(model.name), context \(context)")
        for (name, history, text) in cases {
            for level in [nil] + (model.levels ?? []) {
                let input = TurnInput(instructions: instructions, history: history, text: text, screenshot: screenshot, tools: .mac), thinking = level ?? "off"
                let sent = input.text.count + history.reduce(0) { $0 + $1.text.count }, start = ContinuousClock.now
                var usage = Usage()
                do {
                    for try await event in Connection(.local, level: level, local: model).brain(key: nil).turn(input) {
                        if case .usage(let spent) = event { usage = spent }
                    }
                    print("PASS  \(name), thinking \(thinking): \(sent) characters offered, read \(usage.input) tokens, wrote \(usage.output), \(context - usage.input - usage.output) left, \(start.duration(to: .now).components.seconds) s")
                } catch {
                    print("FAIL  \(name), thinking \(thinking): \(sent) characters offered: \(error)")
                }
            }
        }
    }

    private static let place = "Numbers, window “Budget 2026”"

    private static func memory(of exchange: (Int) -> (String, String)) -> [TurnInput.Message] {
        var memory = Memory(), turn = 0
        while memory.messages.count < 2 || memory.messages.reduce(0, { $0 + $1.text.count }) < Memory.characters - 2_000 {
            let (asked, answered) = exchange(turn)
            memory.add(asked: asked, answered: answered)
            turn += 1
        }
        return memory.messages
    }

    private static func talk(_ turn: Int) -> (String, String) {
        let sentence = Sentences.all[turn % Sentences.all.count]
        return (Snapshot.turn("Tell me something about \(sentence.lowercased())", on: "Safari, window “Weekend plans”"), #"say "\#(sentence). It’s a fair point, and I’d keep it in mind for the weekend.""#)
    }

    private static func numbers(_ turn: Int) -> (String, String) {
        (Snapshot.turn("Read me the budget rows", on: place, results: [table(from: turn * 40)]), #"say "Row \#(turn * 40) starts at 1,284.50 and the total is 48,213.75.""#)
    }

    private static func table(from row: Int) -> String {
        var lines = ["Read “Budget 2026”:"], total = 0
        for index in row... {
            let line = "Row \(index): \((index * 7_919) % 100_000).\(index % 100) | \((index * 104_729) % 10_000).\((index * 13) % 100) | 2026-\(index % 12 + 1)-\(index % 28 + 1)"
            total += line.count + 1
            guard total < 6_000 else { break }
            lines.append(line)
        }
        return lines.joined(separator: "\n")
    }
}
