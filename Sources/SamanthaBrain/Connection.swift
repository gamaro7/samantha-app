import Foundation

public struct LocalModel: Codable, Equatable, Sendable {
    public var server: URL
    public var name: String
    public var billions: Double?
    public var context: Int?
    public var levels: [String]?

    public init(server: URL = Self.ollama, name: String, billions: Double? = nil, context: Int? = nil, levels: [String]? = nil) {
        (self.server, self.name, self.billions, self.context, self.levels) = (server, name, billions, context, levels)
    }

    public static let ollama = URL(string: "http://localhost:11434/v1")!
    public static let baseline = 20.0
    public static let leastContext = 32_768
    static let on = "on"

    public static func isSmall(_ billions: Double?) -> Bool { billions.map { $0 < baseline } ?? false }

    public var isCloud: Bool { name.hasSuffix("cloud") }
    public var host: String { server.host() ?? "" }
    public var staysOnThisMac: Bool { !isCloud && ["localhost", "127.0.0.1", "::1"].contains(host) }
}

public struct Connection: Codable, Equatable, Sendable {
    public enum Provider: String, Codable, CaseIterable, Sendable {
        case local, claude, deepSeek, openAI
    }

    public let provider: Provider
    private let chosen: String?
    public var local: LocalModel?

    private enum CodingKeys: String, CodingKey { case provider, chosen = "level", local }
    private enum OldKeys: String, CodingKey { case isSmart }

    public init(_ provider: Provider, level: String? = nil, local: LocalModel? = nil) {
        (self.provider, chosen, self.local) = (provider, level, provider == .local ? local : nil)
    }

    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self), old = try decoder.container(keyedBy: OldKeys.self)
        let wasSmart = try old.decodeIfPresent(Bool.self, forKey: .isSmart) == true
        self.init(
            try saved.decode(Provider.self, forKey: .provider), level: try saved.decodeIfPresent(String.self, forKey: .chosen) ?? (wasSmart ? "low" : nil),
            local: try saved.decodeIfPresent(LocalModel.self, forKey: .local))
    }

    public var levels: [String] {
        switch provider {
        case .claude: ClaudeBrain.levels
        case .deepSeek: CompatibleBrain.Server.deepSeek.levels
        case .openAI: OpenAIBrain.levels
        case .local: local?.levels ?? []
        }
    }

    public var level: String? { chosen.flatMap { levels.contains($0) ? $0 : nil } }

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
        case .openAI: OpenAIBrain.base
        case .local: (local ?? LocalModel(name: "")).server
        }
    }

    public func brain(key: String?, temperature: Double? = nil) -> any Brain {
        switch provider {
        case .claude: ClaudeBrain(level: level, key: key)
        case .deepSeek: CompatibleBrain(.deepSeek, level: level, key: key, temperature: temperature)
        case .openAI: OpenAIBrain(level: level, key: key)
        case .local: local.map { CompatibleBrain(.local($0), level: level, key: nil) } ?? NoAI()
        }
    }
}
