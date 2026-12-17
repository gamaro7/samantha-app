import Foundation
import SamanthaBrain
import SamanthaCore

/// The AI connections a test can use, by name.
enum Connections {
    static func claude(_ options: Options) throws -> ClaudeBrain {
        let name = options.string("model", "haiku")
        let models: [String: ClaudeBrain.Model] = ["haiku": .haiku, "sonnet": .sonnet, "opus": .opus]
        guard let model = models[name] else { throw BenchError("Unknown model \(name)") }
        guard let thinking = ClaudeBrain.Thinking(rawValue: options.string("thinking", "off")) else {
            throw BenchError("Use --thinking off or lowEffort")
        }
        return ClaudeBrain(model: model, thinking: thinking)
    }

    static func chatGPT(_ options: Options) async throws -> (ChatGPTBrain, model: String) {
        let account = ChatGPTAccount()
        let models = try await ChatGPTBrain.models(for: account)
        print("Models on this plan: \(models.map(\.id).joined(separator: ", "))")
        // Fast is the default, so prefer a small model when the plan lists one.
        let asked = options.string("model", "")
        guard let model = models.first(where: { asked.isEmpty ? $0.id.contains("mini") : $0.id == asked })
            ?? (asked.isEmpty ? models.first : nil)
        else { throw BenchError("No such model on this plan") }
        return (ChatGPTBrain(account: account, model: model.id), model.id)
    }

    static func samantha() throws -> Profile {
        let name = "Profiles/samantha.json"
        let places = [Bundle.main.resourceURL, URL(filePath: FileManager.default.currentDirectoryPath)].compactMap { $0 }
        guard let data = places.lazy.compactMap({ try? Data(contentsOf: $0.appending(path: name)) }).first else {
            throw BenchError("\(name) is missing")
        }
        return try Profile.load(from: data)
    }
}

/// A stand-in that answers after a fixed wait, to measure everything except the AI.
struct FakeBrain: Brain {
    let delay: Duration
    func prepare(instructions: String) async throws {}
    func turn(_ input: TurnInput) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            Task {
                try? await Task.sleep(for: delay)
                continuation.yield(.text("say \"That's a lovely question, let me think about it. "))
                continuation.yield(.text("I'd go with the second one.\"\n"))
                continuation.finish()
            }
        }
    }
    func interrupt() async {}
}
