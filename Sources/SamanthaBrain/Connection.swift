import Foundation

/// Which AI answers, as the user set it up. The key isn't part of it: that stays in the Keychain.
public struct Connection: Codable, Equatable, Sendable {
    public enum Provider: String, Codable, CaseIterable, Sendable {
        case claude, chatGPT, deepSeek
        /// OpenAI by API key, or any server that speaks the same language.
        case other
    }

    static let openAIModels = ["gpt-6-luna", "gpt-6.1-terra"]

    public var provider = Provider.claude
    /// The stronger model always, and not only after two failed rounds.
    public var isSmart = false
    /// These three are only for `other`.
    public var address = "https://api.openai.com/v1"
    public var model = openAIModels[0]
    public var smartModel = openAIModels[1]

    public init(_ provider: Provider = .claude) { self.provider = provider }

    /// Where its key is kept. A key belongs to one server, so it is never sent to another one.
    public var keyAccount: String? {
        switch provider {
        case .claude: return ClaudeBrain.keyAccount
        case .chatGPT: return nil
        case .deepSeek: return "deepseek-api-key"
        case .other:
            guard let url = try? CompatibleBrain.Server.url(address), let scheme = url.scheme, let host = url.host() else { return nil }
            return "api-key \(scheme)://\(host):\(url.port ?? (scheme == "https" ? 443 : 80))"
        }
    }

    /// A server of the user's own may work without one.
    public var needsKey: Bool {
        switch provider {
        case .claude, .deepSeek: true
        case .chatGPT: false
        case .other: (try? CompatibleBrain.Server.url(address))?.host() == "api.openai.com"
        }
    }

    /// With a key that was typed but not saved yet, or the one in the Keychain.
    public func brain(key typed: String? = nil, keychain: Keychain = Keychain()) throws(CompatibleBrain.Server.AddressProblem) -> any Brain {
        let account = keyAccount, needsKey = needsKey
        let key: @Sendable () throws -> String? = {
            guard let key = try typed ?? account.flatMap({ try keychain.key($0) }) else {
                if needsKey { throw BrainError.notConnected }
                return nil
            }
            return key
        }
        switch provider {
        case .claude: return ClaudeBrain(model: isSmart ? .sonnet : .haiku) { try key() ?? "" }
        case .chatGPT: return ChatGPTBrain(account: ChatGPTAccount(keychain: keychain), isSmart: isSmart)
        case .deepSeek: return CompatibleBrain(.deepSeek, isSmart: isSmart, key: key)
        case .other: return CompatibleBrain(try .init(address: address, model: model, smartModel: smartModel), isSmart: isSmart, key: key)
        }
    }
}
