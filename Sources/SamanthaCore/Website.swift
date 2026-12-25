import Foundation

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

    static func address(named name: String) -> URL? {
        let name = Words.normalized(name).joined()
        return known.filter { $0.value.split(separator: " ").contains { $0 == name } }.keys.min { ($0.count, $0) < ($1.count, $1) }
            .flatMap { URL(string: "https://\($0)") }
    }

    static func isOnTheWeb(_ url: URL) -> Bool { ["http", "https"].contains(url.scheme?.lowercased()) }

    static func plain(_ host: String) -> String {
        let host = host.lowercased()
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private static let wellKnown: Set<String> = [
        "google.com", "youtube.com", "wikipedia.org", "github.com", "apple.com", "icloud.com", "microsoft.com", "live.com", "office.com", "bing.com", "duckduckgo.com", "amazon.com",
        "reddit.com", "x.com", "facebook.com", "instagram.com", "threads.net", "whatsapp.com", "linkedin.com", "netflix.com", "spotify.com", "imdb.com", "stackoverflow.com", "ycombinator.com",
        "openai.com", "chatgpt.com", "claude.ai", "anthropic.com", "slack.com", "notion.so", "discord.com", "telegram.org", "paypal.com", "ebay.com", "booking.com", "airbnb.com",
        "bbc.co.uk", "bbc.com", "cnn.com", "nytimes.com", "theguardian.com", "reuters.com", "weather.com", "yr.no", "openstreetmap.org", "mozilla.org", "swift.org", "python.org",
    ]
    private static let passingOn: Set<Substring> = ["amp", "url", "redirect", "redir", "l.php", "l"]
    private static let sharedEndings: Set<String> = ["ac", "co", "com", "edu", "gob", "gov", "net", "or", "org"]

    static func isThisMac(_ host: String) -> Bool { ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host) }

    private static func ownLabels(of host: String) -> Int {
        let labels = plain(host).split(separator: ".")
        return labels.count > 2 && labels.last!.count == 2 && sharedEndings.contains(String(labels[labels.count - 2])) ? 3 : 2
    }

    static func isHome(_ host: String) -> Bool { plain(host).split(separator: ".").count == ownLabels(of: host) }

    static func brand(of host: String) -> String {
        let labels = plain(host).split(separator: ".")
        return labels.count < 2 ? "" : String(labels[max(0, labels.count - ownLabels(of: host))])
    }

    static func subdomains(of host: String) -> [String] { plain(host).split(separator: ".").dropLast(ownLabels(of: host)).map(String.init) }

    static func isWellKnown(_ host: String) -> Bool {
        let host = plain(host)
        return wellKnown.contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    static func passesOn(_ path: String) -> Bool { path.lowercased().split(separator: "/").first.map(passingOn.contains) ?? false }

    static func holdsAddress(_ query: String?) -> Bool { query?.contains(/=\s*(\w+:)?[\/]{2}/) ?? false }

    static func isNamed(_ host: String, in said: String) -> Bool {
        let host = plain(host), words = Words.normalized(said)
        if known[host]?.split(separator: " ").contains(where: { words.contains(String($0)) }) == true { return true }
        return said.lowercased().replacing(/\s+dot\s+/, with: ".").matches(of: /[\p{L}\p{N}\-]+(\.[\p{L}\p{N}\-]+)+/).contains { plain(String($0.output.0)) == host }
    }

    static func typed(_ text: String) -> (isAddress: Bool, url: URL?) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines), first = text.prefix { !$0.isWhitespace }, host = first.prefix { !"/?#\\".contains($0) }
        let isAlone = first.count == text.count || host.count < first.count, isNumber = host.wholeMatch(of: /\d+(\.\d+){0,2}/) != nil
        let isAddress = isAlone && !isNumber && host.trimmingCharacters(in: ["."]).contains(where: ".。．｡%\u{40}".contains)
        return (isAddress, isAddress ? URL(string: "https://\(text)") : nil)
    }

    static func names(of host: String) -> [[String]] {
        let host = plain(host)
        return (known[host]?.split(separator: " ").map { [String($0)] } ?? []) + [Words.normalized(host)]
    }
}
