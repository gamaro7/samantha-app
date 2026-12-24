import Foundation
import SamanthaCore
import SamanthaSpeech

enum AppNameBench {
    private static let apps = [
        "Activity Monitor", "Affinity Designer", "Airtable", "App Store", "Arc", "Audacity", "Blender", "Books", "Brave Browser", "Calculator", "Calendar", "ChatGPT", "Claude",
        "Codex", "Contacts", "Cursor", "DaVinci Resolve", "Discord", "Docker", "Dropbox", "Evernote", "FaceTime", "Figma", "Final Cut Pro", "Finder", "Firefox", "GarageBand",
        "Ghostty", "GitHub Desktop", "Google Chrome", "Grok", "HandBrake", "iTerm", "Keynote", "Linear", "Logic Pro", "Maps", "Messages", "Microsoft Excel", "Microsoft Outlook",
        "Microsoft Teams", "Microsoft Word", "Miro", "Music", "Notes", "Notion", "Numbers", "OBS", "Obsidian", "Ollama", "Pages", "Photos", "Pixelmator Pro", "Postman", "Preview",
        "Raycast", "Reminders", "Safari", "Signal", "Sketch", "Slack", "Spotify", "Steam", "Sublime Text", "Telegram", "Terminal", "TextEdit", "Things", "Todoist", "Trello",
        "Visual Studio Code", "VLC", "Warp", "WhatsApp", "Xcode", "Zed", "zoom.us",
    ]

    private struct Heard: Codable { let app: String, voice: String, text: String }

    static func run(_ options: Options) async throws {
        let heard = try await options.string("texts", "").isEmpty ? listen(options) : JSONDecoder().decode([Heard].self, from: Data(contentsOf: URL(filePath: options.string("texts", ""))))
        let names = heard.map { (app: $0.app, name: name(in: $0.text), text: $0.text) }
        var right = 0, wrong = 0, others = 0
        for one in names {
            let found = one.name.flatMap { app($0, among: apps) }
            if found == one.app { right += 1 } else {
                if found != nil { wrong += 1 }
                print("  \(one.app): heard “\(one.text)”, \(found.map { "opens \($0)" } ?? "nothing opens")")
            }
            if let other = one.name.flatMap({ app($0, among: apps.filter { $0 != one.app }) }) {
                others += 1
                print("  without \(one.app): “\(one.text)” opens \(other)")
            }
        }
        print("The right app: \(right) of \(names.count). Another app: \(wrong). Another app when it isn't installed: \(others)")
    }

    private static func name(in text: String) -> String? {
        if case .open(let name)? = InstantCommand.parse(text) { name } else { nil }
    }

    private static func app(_ name: String, among apps: [String]) -> String? {
        if case .app(let app)? = Opening(name, apps: apps, home: .homeDirectory) { app } else { nil }
    }

    private static func listen(_ options: Options) async throws -> [Heard] {
        let (voices, suffix) = HearingBench.voices(options), times = options.int("times", 3)
        let items = apps.enumerated().flatMap { index, app in
            (0..<times).map { Recordings.Item(text: "Open \(app == "zoom.us" ? "Zoom" : app).", voice: voices[(index + $0 * 3) % voices.count], noise: $0 % 2 == 0 ? nil : 20) }
        }
        let texts = try await HearingBench.texts(of: Recordings.load("appnames" + suffix, items))
        let heard = zip(items.indices, items).map { Heard(app: apps[$0 / times], voice: $1.voice, text: texts[$0]) }
        let file = options.string("save", "")
        if !file.isEmpty { try JSONEncoder().encode(heard).write(to: URL(filePath: file)) }
        return heard
    }
}
