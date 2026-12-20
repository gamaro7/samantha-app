import SamanthaCore

enum MenuKeys {
    private static let items: [String: [KeyCombo: [String]]] = [
        "Mail": [KeyCombo([.cmd], "delete"): ["Edit", "Delete"]],
        "Finder": [KeyCombo([.cmd], "delete"): ["File", "Move to Trash"]],
    ]

    static func keyMenu(_ combo: KeyCombo, in app: String) -> ActionContext.KeyMenu { items[app]?[combo].map { .item($0) } ?? .none }
}
