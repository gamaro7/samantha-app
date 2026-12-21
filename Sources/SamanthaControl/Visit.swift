import Foundation

struct Visit: Equatable, Sendable {
    enum Stage { case onItsWay, there, unknown }

    let address: String?, before: URL?

    func stage(page: URL?, bar: String?) -> Stage {
        let address = address.map(Self.plain)
        if let page, page.isSite, page != before || address.map({ Self.plain(page.absoluteString).hasPrefix($0) }) == true { return .there }
        guard let address, let bar = bar.map(Self.plain), !bar.isEmpty else { return .unknown }
        return address.hasPrefix(bar) || bar.hasPrefix(address) ? .onItsWay : .unknown
    }

    private static func plain(_ address: String) -> String { String(address.lowercased().trimmingPrefix(/(https?:\/\/)?(www\.)?/).replacing(/\/$/, with: "")) }
}

extension URL {
    var isSite: Bool { ["http", "https", "file"].contains(scheme?.lowercased()) }
}
