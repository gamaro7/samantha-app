import Foundation

struct BrowserProfile {
    let folder = URL.temporaryDirectory.appending(path: "samantha-browser-\(UUID())", directoryHint: .isDirectory)
    private let app: String

    init(for app: String) throws {
        self.app = app
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard app == "Firefox" else { return }
        let settings = [
            "browser.aboutwelcome.enabled": false, "browser.preonboarding.enabled": false, "datareporting.policy.dataSubmissionEnabled": false,
            "browser.shell.checkDefaultBrowser": false, "termsofuse.bypassNotification": true, "browser.tabs.warnOnClose": false,
        ]
        try Data(settings.map { "user_pref(\"\($0)\", \($1));" }.joined(separator: "\n").utf8).write(to: folder.appending(path: "user.js"))
    }

    func open(_ link: String? = nil, _ extra: [String] = []) throws {
        let own = app == "Firefox" ? ["-profile", folder.path] : ["--user-data-dir=\(folder.path)", "--no-first-run", "--no-default-browser-check"]
        try AppProbe.shell("/usr/bin/open", (app == "Safari" ? ["-a", app] : ["-na", app, "--args"] + own + extra) + (link.map { [$0] } ?? []))
    }

    func remove() { try? FileManager.default.removeItem(at: folder) }
}
