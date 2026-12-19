import Foundation

enum Conversation {
    static func people(app: String, window: String) -> [String] {
        let title = window.trimmingCharacters(in: .whitespaces)
        let names: Substring? = switch app {
        case "Messages": title == "Messages" ? nil : title[...]
        case "Slack":
            if let channel = title.firstMatch(of: #/^(?:[!*] )?#?(.+?) \(Channel\) - /#)?.1 { "#" + channel } else { title.firstMatch(of: #/^(?:[!*] )?(.+?) \((?:DM|Group DM)\) - /#)?.1 }
        case "Discord": title.firstMatch(of: #/^(?:\(\d+\) )?@?(.+?)(?: \| .+)? - Discord$/#)?.1
        case "Microsoft Teams": title.firstMatch(of: #/^(?:\(\d+\) )?Chat \| (.+?) \| /#)?.1
        default: nil
        }
        return names?.split { ",&".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } ?? []
    }
}

extension ActionContext {
    public init(_ origin: Origin, said: String, app: String, isBrowser: Bool, window: String, page: URL?, tree: ScreenTree) {
        let host = (tree.page ?? page).flatMap { ["http", "https"].contains($0.scheme?.lowercased()) ? $0.host()?.lowercased() : nil }
        self.init(origin, said: said, app: app, site: isBrowser ? host ?? "" : nil)
        self.window = window
        recipients = tree.addressees
        if recipients.isEmpty { recipients = Conversation.people(app: app, window: window) }
        if recipients.isEmpty, let assistant = (site.map { Website.names(of: $0).flatMap(\.self) } ?? [app]).first(where: Assistant.isApp) {
            recipients = [assistant]
        }
        focus = tree.focused.map(tree.target)
        defaultButton = tree.defaultButton(from: tree.focused).map(tree.target)
    }
}
