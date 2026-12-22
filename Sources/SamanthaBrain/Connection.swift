import Foundation

public struct LocalModel: Codable, Equatable, Sendable {
    public var server: URL
    public var name: String
    public var billions: Double?
    public var context: Int?

    public init(server: URL = Self.ollama, name: String, billions: Double? = nil, context: Int? = nil) {
        (self.server, self.name, self.billions, self.context) = (server, name, billions, context)
    }

    public static let ollama = URL(string: "http://localhost:11434/v1")!
    public static let baseline = 20.0
    public static let leastContext = 32_768

    public static func isSmall(_ billions: Double?) -> Bool { billions.map { $0 < baseline } ?? false }

    public var isCloud: Bool { name.hasSuffix("cloud") }
    public var host: String { server.host() ?? "" }
    public var staysOnThisMac: Bool { !isCloud && ["localhost", "127.0.0.1", "::1"].contains(host) }
}

public struct Connection: Codable, Equatable, Sendable {
    public enum Provider: String, Codable, CaseIterable, Sendable {
        case local, claude, deepSeek, openAI
    }

    public var provider: Provider
    public var isSmart: Bool
    public var local: LocalModel?

    public init(_ provider: Provider, isSmart: Bool = false, local: LocalModel? = nil) {
        (self.provider, self.isSmart, self.local) = (provider, isSmart, provider == .local ? local : nil)
    }

    public var keyAccount: String {
        switch provider {
        case .claude: "claude-api-key"
        case .deepSeek: "deepseek-api-key"
        case .openAI: "openai-api-key"
        case .local: "local-api-key"
        }
    }

    public var server: URL {
        switch provider {
        case .claude: ClaudeBrain.endpoint
        case .deepSeek: CompatibleBrain.Server.deepSeek.base
        case .openAI: CompatibleBrain.Server.openAI.base
        case .local: (local ?? LocalModel(name: "")).server
        }
    }

    public func brain(key: String?, temperature: Double? = nil) -> any Brain {
        switch provider {
        case .claude: ClaudeBrain(model: isSmart ? .sonnet : .haiku, key: key)
        case .deepSeek: CompatibleBrain(.deepSeek, isSmart: isSmart, key: key, temperature: temperature)
        case .openAI: CompatibleBrain(.openAI, isSmart: isSmart, key: key)
        case .local: local.map { CompatibleBrain(.local($0), isSmart: isSmart, key: nil) } ?? NoAI()
        }
    }
}
