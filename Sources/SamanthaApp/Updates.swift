import Foundation
import SamanthaCore

/// Looks for a newer version on GitHub, at most once a day unless asked. Nothing about the user or this Mac is sent.
@MainActor
@Observable
final class Updates {
    enum State: Equatable { case unknown, checking, upToDate, newer(String, URL), failed }

    private(set) var state = State.unknown
    private(set) var checked: Date?
    static let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    /// Such as `owner/name`. `make app` writes it into the app. Without it there is nowhere to look.
    static let repository = (Bundle.main.object(forInfoDictionaryKey: "SamanthaRepository") as? String)
        .flatMap { $0.wholeMatch(of: /[A-Za-z0-9-]+\/[A-Za-z0-9._-]+/) == nil ? nil : $0 }

    init() { checked = UserDefaults.standard.object(forKey: "checkedForUpdates") as? Date }

    /// For pictures.
    init(picture state: State) { (self.state, checked) = (state, .now) }

    func checkDaily() {
        if checked.map({ Date.now.timeIntervalSince($0) > 86_400 }) ?? true { check() }
    }

    func check() {
        guard state != .checking, let repository = Self.repository else { return }
        state = .checking
        Task {
            state = await Self.look(repository)
            guard state != .failed else { return }
            checked = .now
            UserDefaults.standard.set(checked, forKey: "checkedForUpdates")
        }
    }

    private static func look(_ repository: String) async -> State {
        let latest = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        var request = URLRequest(url: latest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request), let status = (response as? HTTPURLResponse)?.statusCode else { return .failed }
        return read(data, status: status, current: current, repository: repository)
    }

    static func read(_ data: Data, status: Int, current: String, repository: String) -> State {
        struct Release: Decodable { let tag_name: String, html_url: URL }
        // Nothing has been released yet.
        if status == 404 { return .upToDate }
        guard status == 200, let release = try? JSONDecoder().decode(Release.self, from: data), let new = AppVersion(release.tag_name), let mine = AppVersion(current)
        else { return .failed }
        // Only to this project on GitHub, whatever the answer says.
        guard release.html_url.absoluteString.lowercased().hasPrefix("https://github.com/\(repository.lowercased())/releases/") else { return .failed }
        return new > mine ? .newer(String(release.tag_name.drop { $0 == "v" }), release.html_url) : .upToDate
    }
}
