import AppKit
import SamanthaBrain

@MainActor
@Observable
final class AISettings {
    private(set) var connection: Connection?
    private(set) var connected: Set<Connection.Provider> = []
    private(set) var chatGPTName: String?
    var draft: Connection?
    private(set) var problem: String?
    private(set) var isChecking = false
    var explainsPlan = false

    @ObservationIgnored let brain: CurrentBrain
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private let keychain: Keychain
    @ObservationIgnored private let settings: UserDefaults
    @ObservationIgnored private let account: ChatGPTAccount
    @ObservationIgnored private var work: Task<Void, Never>?

    init(picture connection: Connection?, connected: Set<Connection.Provider>, draft: Connection? = nil, problem: String? = nil) {
        (keychain, settings, account) = (Keychain(service: "app.samantha.pictures"), UserDefaults(), ChatGPTAccount())
        (self.connection, self.connected, self.draft, self.problem, brain) = (connection, connected, draft, problem, CurrentBrain(ClaudeBrain { "" }))
    }

    init(keychain: Keychain = Keychain(), settings: UserDefaults = .standard) {
        (self.keychain, self.settings, account) = (keychain, settings, ChatGPTAccount(keychain: keychain))
        let saved = settings.data(forKey: "connection").flatMap { try? JSONDecoder().decode(Connection.self, from: $0) }
        connection = saved
        brain = CurrentBrain(saved.flatMap { try? $0.brain(keychain: keychain) } ?? NoAI())
    }

    func refresh() async {
        var found = Set([Connection.Provider.claude, .deepSeek, .other].filter { provider in
            let one = with(provider)
            if let account = one.keyAccount, (try? keychain.key(account)) != nil { return true }
            return provider == .other && connection?.provider == .other && !one.needsKey
        })
        if (try? await account.isSignedIn) == true { found.insert(.chatGPT) }
        (connected, chatGPTName) = (found, try? await account.email)
    }

    private func with(_ provider: Connection.Provider) -> Connection {
        var new = connection ?? Connection(provider)
        new.provider = provider
        return new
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
        start { [self] in
            try await draft.brain(key: key.isEmpty ? nil : key, keychain: keychain).check()
            if !key.isEmpty, let place = draft.keyAccount { try keychain.save(Data(key.utf8), place) }
            take(draft)
        }
    }

    func signIn() {
        start { [self] in
            try await account.signIn { url in _ = await MainActor.run { NSWorkspace.shared.open(url) } }
            take(with(.chatGPT))
            explainsPlan = !settings.bool(forKey: "explainedPlan")
            settings.set(true, forKey: "explainedPlan")
            NSApp.activate()
        }
    }

    func disconnect(_ provider: Connection.Provider) {
        cancel()
        Task {
            if provider == .chatGPT { _ = try? await account.signOut() } else if let place = with(provider).keyAccount { try? keychain.delete(place) }
            await refresh()
        }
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
        guard let next = try? new.brain(keychain: keychain) else { return }
        connection = new
        settings.set(try? JSONEncoder().encode(new), forKey: "connection")
        brain.use(next)
        changed()
        Task { await refresh() }
    }

    static func describe(_ error: any Error) -> String {
        switch error {
        case CompatibleBrain.Server.AddressProblem.unreadable: "That doesn’t look like a server’s address."
        case CompatibleBrain.Server.AddressProblem.notEncrypted: "Use an address with https, because your words and your screen are sent there."
        case BrainError.offline: "There is no internet, or no server at this address."
        case BrainError.notConnected: "Paste a key first."
        case BrainError.signedOut: "This key wasn’t accepted."
        case BrainError.noCredit: "The key is right, but the account has no credit."
        case BrainError.limitReached: "The key is right, but its limit is reached for now."
        case BrainError.notEligible, ChatGPTAccount.SignInError.planNotShared: "This plan can’t be used here. An API key works instead."
        case BrainError.failed(let status, let message):
            message.isEmpty ? "It answered with error \(status)." : "It answered: \(message.prefix(160))"
        case is BrainError: "It isn’t answering right now."
        case ChatGPTAccount.SignInError.denied: "You didn’t allow it on OpenAI’s page."
        case ChatGPTAccount.SignInError.timedOut: "The sign-in took longer than five minutes."
        case is ChatGPTAccount.SignInError: "The sign-in didn’t work. Try again."
        default: "The key couldn’t be saved in your Keychain."
        }
    }
}

extension Connection.Provider {
    var name: String {
        switch self {
        case .claude: "Claude"
        case .chatGPT: "ChatGPT"
        case .deepSeek: "DeepSeek"
        case .other: "OpenAI or a local model"
        }
    }

    var company: String {
        switch self {
        case .claude: "Anthropic"
        case .chatGPT: "OpenAI"
        case .deepSeek: "DeepSeek"
        case .other: "your AI server"
        }
    }

    var keyPage: URL? {
        switch self {
        case .claude: URL(string: "https://platform.claude.com/settings/keys")
        case .deepSeek: URL(string: "https://platform.deepseek.com/api_keys")
        case .other: URL(string: "https://platform.openai.com/api-keys")
        case .chatGPT: nil
        }
    }
}
