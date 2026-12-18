import Foundation

struct Leftovers: Equatable, Sendable {
    struct Part: Equatable, Sendable {
        let name: String
        let url: URL
    }

    enum OtherProgram: Equatable, Sendable {
        case tool(uninstall: String)
        case claudeCode
        case cursor

        var step: String {
            switch self {
            case .tool: "Remove the old samantha command in Terminal:"
            case .claudeCode: "Remove it from Claude Code in Terminal:"
            case .cursor: "In Cursor, open Settings, then MCP, and remove samantha."
            }
        }

        var command: String? {
            switch self {
            case .tool(let uninstall): uninstall
            case .claudeCode: "claude mcp remove samantha -s user"
            case .cursor: nil
            }
        }
    }

    var parts: [Part] = []
    var bytes: Int64 = 0
    var otherPrograms: [OtherProgram] = []

    var isEmpty: Bool { parts.isEmpty && otherPrograms.isEmpty }

    static func find(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Leftovers {
        let files = FileManager.default, old = home.appending(path: ".samantha")
        var found = Leftovers()
        let candidates = [
            ("Speech servers and models", old.appending(path: "services")),
            ("Voice models", old.appending(path: "piper-models")),
            ("Transcripts in plain text", old.appending(path: "conversation.log")),
            ("Logs", old.appending(path: "logs")),
            ("Logs", old.appending(path: "samantha.log")),
        ]
        let agents = home.appending(path: "Library/LaunchAgents")
        let services = ((try? files.contentsOfDirectory(atPath: agents.path)) ?? [])
            .filter { $0.hasPrefix("com.samantha.") && $0.hasSuffix(".plist") }
            .sorted()
            .map { ($0 == "com.samantha.whisper.plist" ? "Speech recognition service" : "Background service", agents.appending(path: $0)) }
        for (name, url) in candidates + services where files.fileExists(atPath: url.path) {
            found.parts.append(Part(name: name, url: url))
            found.bytes += size(of: url)
        }
        if let tool = toolUninstall(home: home) { found.otherPrograms.append(.tool(uninstall: tool)) }
        if registers(in: home.appending(path: ".claude.json")) { found.otherPrograms.append(.claudeCode) }
        if registers(in: home.appending(path: ".cursor/mcp.json")) { found.otherPrograms.append(.cursor) }
        return found
    }

    func moveToTrash(stopping stop: (String) -> Void = Self.stopService, trash: (URL) throws -> Void = Self.trash) throws {
        for part in parts where part.url.lastPathComponent.hasPrefix("com.samantha.") {
            stop(String(part.url.deletingPathExtension().lastPathComponent))
        }
        for part in parts { try trash(part.url) }
    }

    static func stopService(_ label: String) {
        let launchctl = Process()
        launchctl.executableURL = URL(filePath: "/bin/launchctl")
        launchctl.arguments = ["bootout", "gui/\(getuid())/\(label)"]
        launchctl.standardOutput = FileHandle.nullDevice
        launchctl.standardError = FileHandle.nullDevice
        try? launchctl.run()
        launchctl.waitUntilExit()
    }

    static func trash(_ url: URL) throws { try FileManager.default.trashItem(at: url, resultingItemURL: nil) }

    private static func size(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys)) else { return 0 }
        let own = (try? url.resourceValues(forKeys: keys).totalFileAllocatedSize).flatMap { $0 } ?? 0
        return enumerator.reduce(Int64(own)) { total, item in
            guard let file = item as? URL, let values = try? file.resourceValues(forKeys: keys), values.isRegularFile == true else { return total }
            return total + Int64(values.totalFileAllocatedSize ?? 0)
        }
    }

    private static func toolUninstall(home: URL) -> String? {
        let files = FileManager.default
        if files.fileExists(atPath: home.appending(path: ".local/share/uv/tools/samantha").path) { return "uv tool uninstall samantha" }
        if files.fileExists(atPath: home.appending(path: ".local/pipx/venvs/samantha").path) { return "pipx uninstall samantha" }
        let places = [home.appending(path: ".local/bin/samantha").path, "/opt/homebrew/bin/samantha", "/usr/local/bin/samantha"]
        return places.contains { files.fileExists(atPath: $0) } ? "pip uninstall samantha" : nil
    }

    private static func registers(in settings: URL) -> Bool {
        guard let data = try? Data(contentsOf: settings, options: .mappedIfSafe),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let servers = json["mcpServers"] as? [String: Any]
        else { return false }
        return servers["samantha"] != nil
    }
}
