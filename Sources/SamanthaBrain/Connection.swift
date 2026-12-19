import Foundation

public struct Connection: Codable, Equatable, Sendable {
    public enum Provider: String, Codable, CaseIterable, Sendable {
        case claude, deepSeek, openAI
    }

    public var provider: Provider
    public var isSmart: Bool

    public init(_ provider: Provider, isSmart: Bool = false) { (self.provider, self.isSmart) = (provider, isSmart) }

    public var keyAccount: String {
        switch provider {
        case .claude: "claude-api-key"
        case .deepSeek: "deepseek-api-key"
        case .openAI: "openai-api-key"
        }
    }

    public var server: URL {
        switch provider {
        case .claude: ClaudeBrain.endpoint
        case .deepSeek: CompatibleBrain.Server.deepSeek.base
        case .openAI: CompatibleBrain.Server.openAI.base
        }
    }

    public func brain(key: String?, temperature: Double? = nil) -> any Brain {
        switch provider {
        case .claude: ClaudeBrain(model: isSmart ? .sonnet : .haiku, key: key)
        case .deepSeek: CompatibleBrain(.deepSeek, isSmart: isSmart, key: key, temperature: temperature)
        case .openAI: CompatibleBrain(.openAI, isSmart: isSmart, key: key)
        }
    }
}
