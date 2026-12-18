import AppKit
import SamanthaBrain

@MainActor
@Observable
final class AISettings {
    private(set) var connection: Connection?
    private(set) var connected: Set<Connection.Provider> = []
    var draft: Connection?
    private(set) var problem: String?
    private(set) var isChecking = false

    @ObservationIgnored let brain: CurrentBrain
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private let keychain: Keychain
    @ObservationIgnored private let settings: UserDefaults
    @ObservationIgnored private var work: Task<Void, Never>?

    init(picture connection: Connection?, connected: Set<Connection.Provider>, draft: Connection? = nil, problem: String? = nil) {
        (keychain, settings) = (Keychain(service: "app.samantha.pictures"), UserDefaults())
        (self.connection, self.connected, self.draft, self.problem, brain) = (connection, connected, draft, problem, CurrentBrain(NoAI()))
    }

    init(keychain: Keychain = Keychain(), settings: UserDefaults = .standard) {
        (self.keychain, self.settings) = (keychain, settings)
        let saved = settings.data(forKey: "connection").flatMap { try? JSONDecoder().decode(Connection.self, from: $0) }
        connection = saved
        brain = CurrentBrain(saved.map { $0.brain(keychain: keychain) } ?? NoAI())
    }

    var quickBrain: (any Brain)? { connection.map { Connection($0.provider).brain(keychain: keychain) } }

    func refresh() async {
        connected = Set(Connection.Provider.allCases.filter { (try? keychain.key(with($0).keyAccount)) != nil })
    }

    private func with(_ provider: Connection.Provider) -> Connection {
        Connection(provider, isSmart: connection?.isSmart ?? false)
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

    func setSmart(_ isSmart: Bool) {
        guard var new = connection else { return }
        new.isSmart = isSmart
        take(new)
    }

    func connect(key typed: String) {
        guard let draft, !isChecking else { return }
        let key = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return problem = Self.describe(BrainError.notConnected) }
        start { [self] in
            try await draft.brain(key: key, keychain: keychain).check()
            try keychain.save(Data(key.utf8), draft.keyAccount)
            take(draft)
        }
    }

    func disconnect(_ provider: Connection.Provider) {
        cancel()
        try? keychain.delete(with(provider).keyAccount)
        connected.remove(provider)
        if connection?.provider == provider, let other = Connection.Provider.allCases.first(where: connected.contains) {
            take(with(other))
        } else if connection?.provider == provider {
            connection = nil
            settings.removeObject(forKey: "connection")
            brain.use(NoAI())
            changed()
        }
        Task { await refresh() }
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
            await refresh()
        }
    }

    private func take(_ new: Connection) {
        connection = new
        settings.set(try? JSONEncoder().encode(new), forKey: "connection")
        brain.use(new.brain(keychain: keychain))
        changed()
        Task { await refresh() }
    }

    static func describe(_ error: any Error) -> String {
        switch error {
        case BrainError.offline: "There is no internet connection."
        case BrainError.notConnected: "Paste a key first."
        case BrainError.keyRejected: "This key wasn’t accepted."
        case BrainError.noCredit: "The key is right, but the account has no credit."
        case BrainError.limitReached: "The key is right, but its limit is reached for now."
        case BrainError.failed(let status, let message):
            message.isEmpty ? "It answered with error \(status)." : "It answered: \(message.prefix(160))"
        case is BrainError: "It isn’t answering right now. Try again in a moment."
        default: "The key couldn’t be saved in your Keychain."
        }
    }
}

extension Connection.Provider {
    var name: String {
        switch self {
        case .claude: "Claude"
        case .deepSeek: "DeepSeek"
        case .openAI: "OpenAI"
        }
    }

    var company: String {
        switch self {
        case .claude: "Anthropic"
        case .deepSeek: "DeepSeek"
        case .openAI: "OpenAI"
        }
    }

    var keyPage: URL {
        switch self {
        case .claude: URL(string: "https://platform.claude.com/settings/keys")!
        case .deepSeek: URL(string: "https://platform.deepseek.com/api_keys")!
        case .openAI: URL(string: "https://platform.openai.com/api-keys")!
        }
    }

    var billingPage: URL {
        switch self {
        case .claude: URL(string: "https://platform.claude.com/settings/billing")!
        case .deepSeek: URL(string: "https://platform.deepseek.com/top_up")!
        case .openAI: URL(string: "https://platform.openai.com/settings/organization/billing/overview")!
        }
    }
}
