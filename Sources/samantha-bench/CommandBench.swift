import AppKit
import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SamanthaTesting

enum CommandBench {
    static func run(_ options: Options) async throws {
        let path = options.string("picture", ""), picture = path.isEmpty ? nil : try Photograph(file: path)
        if options.string("connection", "") != "claude" {
            let (brain, name) = try Connections.brain(options)
            return try await run(brain, name: name, picture: picture, only: options.string("only", ""))
        }
        let modes = options.string("thinking", "both") == "both" ? ["off", "lowEffort"] : [options.string("thinking", "off")]
        let key = try Connections.savedKey(.claude)
        for mode in modes {
            let brain = try Connections.claude(options.with("thinking", mode), key: key)
            try await run(brain, name: "Claude \(options.string("model", "haiku")), thinking \(mode)", picture: picture, only: options.string("only", ""))
        }
    }

    static func run(_ brain: any Brain, name: String, picture: Photograph?, only: String = "") async throws {
        let instructions = Instructions.text(for: try Stage.store().profiles[0])
        let image = try DrawnScreen.jpeg()
        try await brain.prepare(instructions: instructions, tools: .mac)

        var firstWord = Timings(), firstLine = Timings()
        var valid = 0, refused = 0, sensible = 0, doneInOne = 0, images = 0, unjudged = 0
        var usage = Usage()
        let scenarios = Scenario.all.filter { only.isEmpty || only == $0.name }, pictures = scenarios.count(where: \.image)
        print("\n\(name)")
        for scenario in scenarios {
            var screen = scenario.screen
            if scenario.image { screen.imageSize = (DrawnScreen.width, DrawnScreen.height) } else if let picture { screen.imageSize = (picture.width, picture.height) }
            let shown = scenario.image ? image : picture?.jpeg
            let input = TurnInput(
                instructions: instructions,
                history: scenario.history.flatMap {
                    [.init(.user, Snapshot.turn($0.user, on: scenario.screen.place)), .init(.assistant, $0.reply)]
                },
                text: Snapshot.turn(scenario.request, on: screen.text),
                screenshot: shown.map { .init(jpeg: $0) }, tools: .mac)

            var answer: Answer?
            for tried in 1...Judging.tries {
                do {
                    answer = try await Answer(brain, input)
                    break
                } catch let error as BrainError where error.endsTheRun {
                    throw BenchError("The AI can't be used: \(Session.notice(for: error).text)")
                } catch let error as BrainError where error.mayPass {
                    print("  NET    \(scenario.name): \(Session.notice(for: error).text)\(tried < Judging.tries ? " Trying it again." : "")")
                    if tried == Judging.tries { unjudged += 1 }
                } catch {
                    print("  ERROR  \(scenario.name): \(error)")
                    refused += 1
                    break
                }
            }
            guard let answer else { continue }
            let (actions, problems, word, line) = (answer.actions, answer.problems, answer.word, answer.line)
            usage.add(answer.usage)
            if let word { firstWord.add(word) }
            if let line { firstLine.add(line) }
            if scenario.image { images += 1 }
            valid += actions.count
            refused += problems.count
            let sense = scenario.isSensible(actions)
            if sense { sensible += 1 }
            if scenario.makesSense(actions) { doneInOne += 1 }
            print(String(format: "  %@ %5.0f ms  %@: %@", sense ? "ok   " : "CHECK", word ?? .nan, scenario.name, "\(actions)"))
            for problem in problems { print("         refused (\(problem.reason)): \(problem.line)") }
        }
        print("First word  \(firstWord.summary)\nFirst line  \(firstLine.summary)")
        print("Tokens in \(usage.input), of which cached \(usage.cachedInput), out \(usage.output)")
        let share = Double(valid) / Double(max(valid + refused, 1)) * 100
        report("\(name), at least 95% of lines valid", share >= 95, String(format: "%d of %d, %.1f%%", valid, valid + refused, share))
        report("\(name), screenshots accepted", images == pictures, "\(images) of \(pictures)")
        let limit = picture == nil ? 1.0 : 1.2
        report("\(name), typical first word under \(limit) s\(picture == nil ? "" : " with a picture every turn")", firstWord.typical < limit * 1_000, firstWord.summary)
        print("Sensible for the request, done or a right first step: \(sensible) of \(scenarios.count). Done in one reply: \(doneInOne)")
        if unjudged > 0 { report("\(name), every request answered", false, "\(unjudged) not judged because the AI or the network kept failing") }
    }

    private struct Answer {
        var actions: [Action] = [], problems: [CommandParser.Refusal] = []
        var word: Double?, line: Double?
        var usage = Usage()

        init(_ brain: any Brain, _ input: TurnInput) async throws {
            var reader = CommandStream()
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
            for try await event in brain.turn(input, patience: brain.firstWordWait ?? Session.Waits().firstWord) {
                switch event {
                case .text(let text):
                    if word == nil { word = start.millisecondsToNow }
                    take(reader.add(text))
                case .refused(let refusal): problems.append(refusal)
                case .thinking: break
                case .usage(let used): usage.add(used)
                }
            }
            take(reader.finish())
        }
    }
}

extension Photograph {
    init(file path: String) throws {
        guard let image = NSImage(contentsOfFile: path), let rep = image.representations.first else { throw BenchError("Can't read \(path)") }
        guard let bitmap = image.tiffRepresentation.flatMap(NSBitmapImageRep.init),
            let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.7])
        else { throw BenchError("Can't make a JPEG of \(path)") }
        self.init(jpeg: jpeg, width: rep.pixelsWide, height: rep.pixelsHigh)
    }
}
