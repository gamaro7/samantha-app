import Foundation

/// Who a chat app would send to, read from the title of its window. Empty for apps that don't say it there, and then
/// "send it to Ana" can't be confirmed, so Samantha asks.
/// A channel begins with "#", because "Ana" is not "#ana-announcements".
enum Conversation {
    static func people(app: String, window: String) -> [String] {
        let title = window.trimmingCharacters(in: .whitespaces)
        let names: Substring? = switch app {
        case "Messages": title == "Messages" ? nil : title[...]
        // "Ana Silva (DM) - Company - Slack"
        case "Slack":
            if let channel = title.firstMatch(of: #/^(?:[!*] )?#?(.+?) \(Channel\) - /#)?.1 { "#" + channel } else { title.firstMatch(of: #/^(?:[!*] )?(.+?) \((?:DM|Group DM)\) - /#)?.1 }
        // "@Ana - Discord" or "#general | Server - Discord"
        case "Discord": title.firstMatch(of: #/^(?:\(\d+\) )?@?(.+?)(?: \| .+)? - Discord$/#)?.1
        // "Chat | Ana Silva | Microsoft Teams"
        case "Microsoft Teams": title.firstMatch(of: #/^(?:\(\d+\) )?Chat \| (.+?) \| /#)?.1
        default: nil
        }
        return names?.split { ",&".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } ?? []
    }
}

extension ActionContext {
    /// Everything that can be read from the window in front. What the action is about is added by its caller.
    public init(_ origin: Origin, said: String, app: String, isBrowser: Bool, window: String, page: URL?, tree: ScreenTree) {
        let host = (tree.page ?? page).flatMap { ["http", "https"].contains($0.scheme?.lowercased()) ? $0.host()?.lowercased() : nil }
        // An app made with web technology goes by its own name. An unknown page is not the same as no page.
        self.init(origin, said: said, app: app, site: isBrowser ? host ?? "" : nil)
        recipients = tree.addressees
        if recipients.isEmpty { recipients = Conversation.people(app: app, window: window) }
        focus = tree.focused.map(tree.target)
        defaultButton = tree.defaultButton(from: tree.focused).map(tree.target)
    }
}
