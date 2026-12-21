import Foundation

struct BrowserProfile {
    let folder = URL.temporaryDirectory.appending(path: "samantha-browser-\(UUID())", directoryHint: .isDirectory)
    private let app: String

    init(for app: String) throws {
        self.app = app
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard app == "Firefox" else {
            try FileManager.default.createDirectory(at: folder.appending(path: "Default"), withIntermediateDirectories: true)
            let downloads = folder.appending(path: "Downloads"), asks = app == "Brave Browser"
            try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
            for number in 0..<(asks ? 3_000 : 0) { try Data().write(to: downloads.appending(path: "File \(number)")) }
            let saving: [String: Any] = ["default_directory": downloads.path, "prompt_for_download": asks]
            try JSONSerialization.data(withJSONObject: ["download": saving]).write(to: folder.appending(path: "Default/Preferences"))
            return
        }
        let settings: [String: any CustomStringConvertible] = [
            "browser.aboutwelcome.enabled": false, "browser.preonboarding.enabled": false, "datareporting.policy.dataSubmissionEnabled": false,
            "browser.shell.checkDefaultBrowser": false, "termsofuse.bypassNotification": true, "browser.tabs.warnOnClose": false,
            "browser.download.folderList": 2, "browser.download.dir": "\"\(folder.path)\"",
        ]
        try Data(settings.map { "user_pref(\"\($0)\", \($1));" }.joined(separator: "\n").utf8).write(to: folder.appending(path: "user.js"))
    }

    func open(_ link: String? = nil, _ extra: [String] = []) throws {
        let own = app == "Firefox" ? ["-profile", folder.path] : ["--user-data-dir=\(folder.path)", "--no-first-run", "--no-default-browser-check"]
        try AppProbe.shell("/usr/bin/open", (app == "Safari" ? ["-a", app] : ["-na", app, "--args"] + own + extra) + (link.map { [$0] } ?? []))
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }
}
