import Foundation

/// The names people use for websites. A name counts only for the real address, so `github.xyz` is never GitHub.
enum Website {
    private static let known: [String: String] = [
        "github.com": "github", "gitlab.com": "gitlab", "x.com": "x twitter", "twitter.com": "twitter x", "reddit.com": "reddit", "old.reddit.com": "reddit",
        "facebook.com": "facebook", "messenger.com": "messenger", "instagram.com": "instagram", "threads.com": "threads", "threads.net": "threads",
        "linkedin.com": "linkedin", "youtube.com": "youtube", "mail.google.com": "gmail", "outlook.live.com": "outlook", "outlook.office.com": "outlook",
        "outlook.office365.com": "outlook", "web.whatsapp.com": "whatsapp", "web.telegram.org": "telegram", "app.slack.com": "slack",
        "discord.com": "discord", "teams.microsoft.com": "teams", "chatgpt.com": "chatgpt", "claude.ai": "claude", "grok.com": "grok",
        "gemini.google.com": "gemini", "perplexity.ai": "perplexity", "notion.so": "notion", "medium.com": "medium", "stackoverflow.com": "stackoverflow",
        "bsky.app": "bluesky", "mastodon.social": "mastodon", "amazon.com": "amazon", "wikipedia.org": "wikipedia", "en.wikipedia.org": "wikipedia",
    ]

    /// Where a site lives that someone calls only by its name: "open YouTube".
    static func address(named name: String) -> URL? {
        let name = Words.normalized(name).joined()
        // Shortest first, so that "outlook" and "x" always mean the same address.
        return known.filter { $0.value.split(separator: " ").contains { $0 == name } }.keys.min { ($0.count, $0) < ($1.count, $1) }
            .flatMap { URL(string: "https://\($0)") }
    }

    static func plain(_ host: String) -> String {
        let host = host.lowercased()
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Each name as words. A site without a well-known name goes by its whole address.
    static func names(of host: String) -> [[String]] {
        let host = plain(host)
        return (known[host]?.split(separator: " ").map { [String($0)] } ?? []) + [Words.normalized(host)]
    }
}
