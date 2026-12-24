import Foundation
import SamanthaCore

package struct Updater: Sendable {
    package enum Step: Equatable, Sendable { case downloading(Int, of: Int), checking, waiting }

    private static let passing: Set<URLError.Code> = [.networkConnectionLost, .notConnectedToInternet, .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed]

    private let app: InstalledApp, download: Download, pauses: [Duration], look: Duration

    package init(
        _ app: InstalledApp, download: Download = Download(session: URLSession(configuration: .ephemeral)), pauses: [Duration] = [.seconds(2), .seconds(5)], look: Duration = .seconds(1)
    ) { (self.app, self.download, self.pauses, self.look) = (app, download, pauses, look) }

    package func install(
        _ release: Release, leave: @Sendable () async -> Bool, open: @escaping @Sendable (URL) async throws -> Void, close: @escaping @Sendable () async -> Void,
        step: @escaping @Sendable (Step) -> Void
    ) async throws(Refusal) {
        let ready = try await prepare(release, step: step)
        while await !leave() {
            step(.waiting)
            guard (try? await Task.sleep(for: look)) != nil else {
                await ready.discard()
                throw .cancelled
            }
        }
        step(.checking)
        let swapping = Task { () -> Refusal? in
            do throws(Refusal) { try await ready.swap(open: open, close: close) } catch { return error }
            return nil
        }
        if let refusal = await swapping.value { throw refusal }
    }

    func prepare(_ release: Release, step: @escaping @Sendable (Step) -> Void) async throws(Refusal) -> Ready {
        guard let new = AppVersion(release.version), let current = AppVersion(app.version), new > current else { throw .notNewer }
        guard let image = release.image else { throw .noImage }
        try app.checkPlace()
        do {
            let stage = try await Stage.make(beside: app.place)
            do {
                try await fetch(image, to: stage.image) { step(.downloading($0, of: image.bytes)) }
                step(.checking)
                try await DiskImage.take(from: stage.image, to: stage.app, through: stage.opening)
                try await app.accept(stage.app, as: new)
                try Task.checkCancellation()
                try FileManager.default.removeItem(at: stage.image)
                return Ready(version: release.version, app: app, stage: stage, number: new)
            } catch {
                await stage.clear()
                throw error
            }
        } catch { throw Refusal(error) }
    }

    private func fetch(_ image: Release.Image, to place: URL, progress: @escaping @Sendable (Int) -> Void) async throws {
        for pause in pauses {
            do { return try await tryOnce(image, to: place, progress) } catch let error as URLError where Self.passing.contains(error.code) { try await Task.sleep(for: pause) }
        }
        try await tryOnce(image, to: place, progress)
    }

    private func tryOnce(_ image: Release.Image, to place: URL, _ progress: @escaping @Sendable (Int) -> Void) async throws {
        try await download.fetch(image.source, to: place, bytes: image.bytes, sha256: image.sha256, mayFollow: Self.isGitHubs, progress: progress)
    }

    package static func finishLast(at place: URL, version: String) async -> Bool { await Stage.finish(beside: place.resolvingSymlinksInPath(), version: version) }

    static func isGitHubs(_ next: URL) -> Bool { next.scheme == "https" && (next.host() == "github.com" || next.host()?.hasSuffix(".githubusercontent.com") == true) }
}

struct Ready: Sendable {
    let version: String, app: InstalledApp, stage: Stage, number: AppVersion

    func discard() async { await stage.clear() }

    func swap(open: @Sendable (URL) async throws -> Void, close: @Sendable () async -> Void, within limit: Duration = .seconds(30)) async throws(Refusal) {
        do {
            guard SignedApp(app.place)?.version == app.version else { throw Refusal.replaced }
            try await app.accept(stage.app, as: number)
            try stage.announce(version)
            try stage.exchange()
        } catch {
            await stage.clear()
            throw Refusal(error)
        }
        if (try? await open(app.place)) != nil, await stage.hasStarted(within: limit) { return await stage.clear() }
        await close()
        guard (try? stage.exchange()) != nil else { throw .notPutBack(version) }
        await stage.clear()
        throw .didNotStart(version, back: app.version)
    }
}
