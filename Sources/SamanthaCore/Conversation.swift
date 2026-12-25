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
        return names.map(split) ?? []
    }

    static func people(writingIn label: String) -> [String] {
        let name = label.firstMatch(of: #/^\s*(?i:(?:type|write|send)(?: .+?)? to|reply to|message to)\s+(.+)$/#)?.1 ?? label.firstMatch(of: #/^\s*(?i:message)\s+([^\p{Ll}\s].*)$/#)?.1
        return name.map { Words.normalized(String($0)).allSatisfy(notNames.contains) ? [] : split($0) } ?? []
    }

    private static let notNames = ScreenTree.messageWords.union(["field", "text", "box", "input", "area", "here", "content", "optional", "required"])

    private static func split(_ names: Substring) -> [String] { names.split { ",&".contains($0) }.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
}

extension ActionContext {
    public init(_ origin: Origin, said: String, app: String, isBrowser: Bool, window: String, page: URL?, tree: ScreenTree) {
        let host = (tree.page ?? page).flatMap { Website.isOnTheWeb($0) ? $0.host()?.lowercased() : nil }
        self.init(origin, said: said, app: app, site: isBrowser ? host ?? "" : nil)
        (self.window, address) = (window, tree.page ?? page)
        recipients = tree.addressees
        if recipients.isEmpty { recipients = Conversation.people(app: app, window: window) }
        if recipients.isEmpty, let assistant = (site.map { Website.names(of: $0).flatMap(\.self) } ?? [app]).first(where: Assistant.isApp) {
            recipients = [assistant]
        }
        if recipients.isEmpty { recipients = tree.namedInMessageFields }
        focus = tree.focused.map(tree.target)
        defaultButton = tree.defaultButton(from: tree.focused).map(tree.target)
    }
}
