import AppKit

@MainActor
enum Clipboard {
    typealias Contents = [[NSPasteboard.PasteboardType: Data]]

    static var count: Int { NSPasteboard.general.changeCount }

    static func put(_ text: String) -> (old: Contents, change: Int) {
        let board = NSPasteboard.general
        let old = (board.pasteboardItems ?? []).map { item in
            item.types.reduce(into: [NSPasteboard.PasteboardType: Data]()) { $0[$1] = item.data(forType: $1) }
        }
        board.clearContents()
        board.setString(text, forType: .string)
        board.setString("", forType: .init("org.nspasteboard.TransientType"))
        return (old, board.changeCount)
    }

    static func putBack(_ lent: (old: Contents, change: Int)) {
        let board = NSPasteboard.general
        guard board.changeCount == lent.change else { return }
        board.clearContents()
        board.writeObjects(lent.old.map { types in
            let item = NSPasteboardItem()
            for (type, data) in types { item.setData(data, forType: type) }
            return item
        })
    }
}
