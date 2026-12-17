import Foundation
import SamanthaBrain
import SamanthaCore

/// Twenty turns with the command language, each on a made-up screen.
enum CommandBench {
    static func run(_ options: Options) async throws {
        if !options.string("connection", "").isEmpty {
            let (brain, name) = try Connections.compatible(options)
            return try await run(brain, name: name)
        }
        let modes = options.string("thinking", "both") == "both" ? ["off", "lowEffort"] : [options.string("thinking", "off")]
        for mode in modes {
            let brain = try Connections.claude(options.with("thinking", mode))
            try await run(brain, name: "Claude \(options.string("model", "haiku")), thinking \(mode)")
        }
    }

    static func run(_ brain: any Brain, name: String) async throws {
        let instructions = Instructions.text(for: try Stage.store().profiles[0])
        let image = try DrawnScreen.jpeg()
        try await brain.prepare(instructions: instructions)

        var firstWord = Timings(), firstLine = Timings()
        var valid = 0, refused = 0, sensible = 0, images = 0
        var usage = Usage()
        print("\n\(name)")
        for scenario in Scenario.all {
            var screen = scenario.screen
            if scenario.image { screen.imageSize = (DrawnScreen.width, DrawnScreen.height) }
            let input = TurnInput(
                instructions: instructions,
                history: scenario.history.flatMap {
                    [.init(.user, Snapshot.turn($0.user, on: scenario.screen.place)), .init(.assistant, $0.reply)]
                },
                text: Snapshot.turn(scenario.request, on: screen.text),
                screenshot: scenario.image ? .init(jpeg: image) : nil)

            var reader = CommandStream()
            var actions: [Action] = []
            var problems: [CommandParser.Refusal] = []
            var word: Double?, line: Double?
            let start = ContinuousClock.now
            func take(_ events: [CommandStream.Event]) {
                for event in events {
                    switch event {
                    case .sentence: if line == nil { line = start.millisecondsToNow }
                    case .action(let action): actions.append(action); if line == nil { line = start.millisecondsToNow }
                    case .refused(let refusal): problems.append(refusal)
                    }
                }
            }
            do {
                for try await event in brain.turn(input) {
                    switch event {
                    case .text(let text):
                        if word == nil { word = start.millisecondsToNow }
                        take(reader.add(text))
                    case .thinking: break
                    case .usage(let used):
                        usage.input += used.input
                        usage.cachedInput += used.cachedInput
                        usage.output += used.output
                    }
                }
                take(reader.finish())
            } catch {
                print("  ERROR  \(scenario.name): \(error)")
                // A bad key or a limit won't fix itself between turns.
                switch error as? BrainError {
                case .notConnected, .signedOut, .noCredit, .limitReached: throw error
                default: break
                }
                refused += 1
                continue
            }
            if let word { firstWord.add(word) }
            if let line { firstLine.add(line) }
            if scenario.image { images += 1 }
            valid += actions.count
            refused += problems.count
            let sense = scenario.makesSense(actions)
            if sense { sensible += 1 }
            print(String(format: "  %@ %5.0f ms  %@: %@", sense ? "ok   " : "CHECK", word ?? .nan, scenario.name, "\(actions)"))
            for problem in problems { print("         refused (\(problem.reason)): \(problem.line)") }
        }
        print("First word  \(firstWord.summary)\nFirst line  \(firstLine.summary)")
        print("Tokens in \(usage.input), of which cached \(usage.cachedInput), out \(usage.output)")
        let share = Double(valid) / Double(max(valid + refused, 1)) * 100
        report("\(name), at least 95% of lines valid", share >= 95, String(format: "%d of %d, %.1f%%", valid, valid + refused, share))
        report("\(name), screenshots accepted", images == 3, "\(images) of 3")
        report("\(name), typical first word under 1.0 s", firstWord.typical < 1_000, firstWord.summary)
        print("Sensible for the request: \(sensible) of \(Scenario.all.count)")
    }
}

/// Whether an app OpenAI hasn't approved can sign in, and one request with a screenshot.
enum ChatGPTBench {
    static func run(_ options: Options) async throws {
        let (brain, model) = try await Connections.chatGPT(options)
        report("ChatGPT sign-in", true, "signed in, using \(model)")
        if options.string("turns", "1") == "all" {
            return try await CommandBench.run(brain, name: "ChatGPT \(model)")
        }
        var screen = Scenario.canvas
        screen.imageSize = (DrawnScreen.width, DrawnScreen.height)
        let input = TurnInput(
            instructions: Instructions.text(for: try Stage.store().profiles[0]),
            text: Snapshot.turn("what does the big title say?", on: screen.text), screenshot: .init(jpeg: try DrawnScreen.jpeg()))
        let start = ContinuousClock.now
        var reply = "", first: Double?
        for try await case .text(let text) in brain.turn(input) {
            if first == nil { first = start.millisecondsToNow }
            reply += text
        }
        report(
            "ChatGPT screenshot request", reply.lowercased().contains("harvest"),
            String(format: "first word after %.0f ms: %@", first ?? .nan, reply))
    }
}
