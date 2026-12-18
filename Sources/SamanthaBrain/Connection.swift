import Foundation

public struct Connection: Codable, Equatable, Sendable {
    public enum Provider: String, Codable, CaseIterable, Sendable {
        case claude, chatGPT, deepSeek
        case other
    }

    static let openAIModels = ["gpt-6-luna", "gpt-6.1-terra"]

    public var provider: Provider
    public var isSmart = false
    public var address = "https://api.openai.com/v1"
    public var model = openAIModels[0]
    public var smartModel = openAIModels[1]

    public init(_ provider: Provider) { self.provider = provider }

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

    public var needsKey: Bool {
        switch provider {
        case .claude, .deepSeek: true
        case .chatGPT: false
        case .other: (try? CompatibleBrain.Server.url(address))?.host() == "api.openai.com"
        }
    }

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
