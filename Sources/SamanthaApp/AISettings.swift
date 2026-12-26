import AppKit
import SamanthaBrain
import SamanthaCore

@MainActor
@Observable
final class AISettings {
    private(set) var connection: Connection?
    private(set) var connected: Set<Connection.Provider> = []
    private(set) var local: LocalModel?
    private(set) var localModels: [String] = []
    var draft: Connection?
    private(set) var problem: String?
    private(set) var isChecking = false

    @ObservationIgnored let brain: CurrentBrain
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private let settings: UserDefaults
    @ObservationIgnored private let keys: SavedKeys
    @ObservationIgnored private var work: Task<Void, Never>?

    init(picture connection: Connection?, connected: Set<Connection.Provider>, draft: Connection?, problem: String?, localModels: [String] = []) {
        settings = UserDefaults()
        keys = SavedKeys(settings: settings, folder: .temporaryDirectory)
        (self.connection, self.connected, self.draft, self.problem, brain) = (connection, connected, draft, problem, CurrentBrain(NoAI()))
        self.localModels = localModels
    }

    init(settings: UserDefaults = .standard, folder: URL) {
        let keys = SavedKeys(settings: settings, folder: folder)
        (self.settings, self.keys) = (settings, keys)
        let saved = settings.data(forKey: "connection").flatMap { try? JSONDecoder().decode(Connection.self, from: $0) }.flatMap { $0.provider != .local || $0.local?.context != nil ? $0 : nil }
        connection = saved
        local = settings.data(forKey: Self.localKey).flatMap { try? JSONDecoder().decode(LocalModel.self, from: $0) }
        brain = CurrentBrain(saved.map { keys.brain(for: $0) } ?? NoAI())
    }

    var quickBrain: (any Brain)? { connection.map { keys.brain(for: Connection($0.provider, local: $0.local)) } }

    private static let localKey = "local-model"

    func refresh() {
        connected = Set(Connection.Provider.allCases.filter { $0 == .local ? local?.context != nil : keys.key(for: with($0)) != nil })
    }

    private func with(_ provider: Connection.Provider) -> Connection {
        Connection(provider, level: connection?.level, local: local)
    }

    func edit(_ provider: Connection.Provider) {
        cancel()
        draft = with(provider)
    }

    func cancel() {
        work?.cancel()
        (draft, problem, isChecking) = (nil, nil, false)
    }

    func use(_ provider: Connection.Provider) {
        cancel()
        take(with(provider))
    }

    func setThinking(_ level: String?) {
        guard let connection else { return }
        take(Connection(connection.provider, level: level, local: connection.local))
    }

    func findLevels(_ ask: (LocalModel) async -> [String]? = LocalTrial.levels) async {
        guard let known = local, known.context != nil, known.levels == nil, let levels = await ask(known), local == known else { return }
        var model = known
        model.levels = levels
        keep(model)
        guard var new = connection, new.provider == .local else { return }
        new.local = model
        take(new)
    }

    func connect(key typed: String) {
        guard let draft, !isChecking else { return }
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return problem = Self.describe(BrainError.notConnected) }
        start { [self] in
            try await draft.brain(key: key).check()
            try keys.save(key, for: draft)
            take(draft)
        }
    }

    func findModels(at typed: String) async {
        guard let server = Self.address(typed) else { return (localModels, problem) = ([], LocalTrial.Problem.noServer.text) }
        do {
            let found = try await LocalTrial.models(at: server)
            (localModels, problem) = (found, nil)
        } catch {
            guard !Task.isCancelled else { return }
            (localModels, problem) = ([], Self.describe(error))
        }
    }

    func connect(server typed: String, model name: String) {
        guard draft != nil, !isChecking, let server = Self.address(typed), !name.isEmpty else { return }
        var model = LocalModel(server: server, name: name)
        start { [self] in
            model.context = try await LocalTrial.run(model).context
            model.billions = await LocalTrial.billions(of: model)
            model.levels = await LocalTrial.levels(of: model)
            keep(model)
            take(with(.local))
        }
    }

    private func keep(_ model: LocalModel) {
        settings.set(try? JSONEncoder().encode(model), forKey: Self.localKey)
        local = model
    }

    func billions(of name: String, at typed: String) async -> Double? {
        guard let server = Self.address(typed), !name.isEmpty else { return nil }
        return await LocalTrial.billions(of: LocalModel(server: server, name: name))
    }

    private static func address(_ typed: String) -> URL? {
        let url = URL(string: typed.trimmingCharacters(in: .whitespacesAndNewlines))
        return url.flatMap { ["http", "https"].contains($0.scheme) && $0.host() != nil ? $0 : nil }
    }

    func disconnect(_ provider: Connection.Provider) {
        cancel()
        if provider == .local {
            settings.removeObject(forKey: Self.localKey)
            local = nil
        } else {
            keys.forget(with(provider))
        }
        connected.remove(provider)
        if connection?.provider == provider, let other = Connection.Provider.allCases.first(where: connected.contains) {
            take(with(other))
        } else if connection?.provider == provider {
            connection = nil
            settings.removeObject(forKey: "connection")
            brain.use(NoAI())
            changed()
        }
        refresh()
    }

    private func start(_ what: @escaping @MainActor () async throws -> Void) {
        work?.cancel()
        (isChecking, problem) = (true, nil)
        work = Task {
            do {
                try await what()
                guard !Task.isCancelled else { return }
                (draft, isChecking) = (nil, false)
            } catch {
                guard !Task.isCancelled else { return }
                (problem, isChecking) = (Self.describe(error), false)
            }
            refresh()
        }
    }

    private func take(_ new: Connection) {
        connection = new
        settings.set(try? JSONEncoder().encode(new), forKey: "connection")
        brain.use(keys.brain(for: new))
        changed()
        refresh()
    }

    static func describe(_ error: any Error) -> String {
        switch error {
        case BrainError.offline: "There is no internet connection."
        case BrainError.notConnected: "Paste a key first."
        case BrainError.keyRejected: "This key wasn’t accepted."
        case BrainError.noCredit: "The key is right, but the account has no credit."
        case BrainError.limitReached: "The key is right, but its limit is reached for now."
        case let problem as LocalTrial.Problem: problem.text
        case BrainError.failed(let status, let message):
            message.isEmpty ? "It answered with error \(status)." : "It answered: \(message.prefix(160))"
        case is BrainError: "It isn’t answering right now. Try again in a moment."
        case Sealer.Problem.noChip: "This Mac has no security chip to seal the key with."
        default: "The key couldn’t be saved."
        }
    }
}

extension LocalModel {
    package static let strengths = "quick for chat and simple steps"

    package static func note(_ billions: Double?) -> String? {
        guard let billions, isSmall(billions) else { return nil }
        let size = billions.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en")))
        let article = ["8", "11", "18"].contains(where: size.hasPrefix) ? "An" : "A"
        return "\(article) \(size)B model is \(strengths). Longer tasks go best from about \(Int(baseline))B."
    }
}

extension LocalTrial.Problem {
    package var text: String {
        switch self {
        case .noServer: "Nothing answers at that address. Start Ollama, LM Studio or llama.cpp’s server, or check the address."
        case .noModels: "That server has no models yet. Download one that reads pictures and uses tools, like qwen3.5:9b in Ollama."
        case .missingModel: "That server doesn’t have this model. Choose another one."
        case .failedToLoad: "The server couldn’t run this model. It may need more memory than this Mac has free."
        case .cloudOff: "This is one of Ollama’s cloud models. Sign in to Ollama and allow cloud models in its settings, then connect again."
        case .cannotSee: "This model can’t read pictures, so it can’t see the screen. Choose a vision model."
        case .toolsRefused: "This model can’t use tools, so it can’t act on the Mac. Choose one that supports tools."
        case .toolsIgnored: "This model read the screen but didn’t use Samantha’s tools, so it can’t act on the Mac. Try a larger model."
        case .contextTooSmall(let tokens?): "This model holds \(Self.counted(tokens)) tokens, and Samantha needs at least \(Self.counted(LocalModel.leastContext)). Raise its context length in the server’s settings, then connect again."
        case .contextUnknown: "This server doesn’t say how much context the model holds, so Samantha can’t check that it has the \(Self.counted(LocalModel.leastContext)) tokens she needs. Use a recent Ollama, LM Studio or llama.cpp."
        case .contextTooSmall(nil): "Samantha’s instructions don’t fit in this model’s context. Raise its context length to \(Self.counted(LocalModel.leastContext)) tokens or more in the server’s settings, then connect again."
        case .misread(let word, let answer) where answer.isEmpty: "This model got the screenshot but gave no answer. The code word on it was \(word). Try a larger vision model."
        case .misread(let word, let answer): "This model got the screenshot but misread it: the code word was \(word), and it answered “\(answer.prefix(60))”. Try a larger vision model."
        case .answered(let message): "It answered: \(message.prefix(160))"
        }
    }

    private static func counted(_ tokens: Int) -> String { tokens.formatted(.number.locale(Locale(identifier: "en"))) }
}

extension Connection {
    var receiver: String {
        guard let local, !local.staysOnThisMac else { return provider.company }
        return local.isCloud ? "Ollama’s cloud" : "the server at \(local.host)"
    }
}

extension Connection.Provider {
    package var name: String {
        switch self {
        case .claude: "Claude"
        case .deepSeek: "DeepSeek"
        case .openAI: "OpenAI"
        case .local: "On this Mac"
        }
    }

    var company: String {
        switch self {
        case .claude: "Anthropic"
        case .deepSeek: "DeepSeek"
        case .openAI: "OpenAI"
        case .local: "the model on this Mac"
        }
    }

    var keyPage: URL {
        switch self {
        case .claude: URL(string: "https://platform.claude.com/settings/keys")!
        case .deepSeek: URL(string: "https://platform.deepseek.com/api_keys")!
        case .openAI: URL(string: "https://platform.openai.com/api-keys")!
        case .local: URL(string: "https://ollama.com/download")!
        }
    }

    var billingPage: URL? {
        switch self {
        case .claude: URL(string: "https://platform.claude.com/settings/billing")!
        case .deepSeek: URL(string: "https://platform.deepseek.com/top_up")!
        case .openAI: URL(string: "https://platform.openai.com/settings/organization/billing/overview")!
        case .local: nil
        }
    }
}
