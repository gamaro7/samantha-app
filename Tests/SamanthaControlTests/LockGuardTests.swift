import Foundation
import Testing

@testable import SamanthaControl

@MainActor @Suite struct LockGuardTests {
    @MainActor private final class Watched {
        let app = Process(), pipe = Pipe()
        private(set) var locks = 0, ends = 0
        private(set) var guardian: LockGuard?
        private var refusals: Int

        init(tick: DispatchTimeInterval = .seconds(60), locksIn time: Duration = .zero, refusals: Int = 0) throws {
            self.refusals = refusals
            (app.executableURL, app.arguments) = (URL(filePath: "/bin/sleep"), ["60"])
            try app.run()
            guardian = LockGuard(
                watching: app.processIdentifier, hearing: pipe.fileHandleForReading, tick: tick, pause: .milliseconds(5),
                lock: { [weak self] in try await self?.lock(in: time) }, end: { [weak self] in self?.ends += 1 })
        }

        private func lock(in time: Duration) async throws {
            locks += 1
            try await Task.sleep(for: time)
            guard refusals == 0 else {
                refusals -= 1
                throw ScreenLock.Failure.refused
            }
        }

        func ends(within limit: Duration = .seconds(5)) async -> Bool {
            let start = ContinuousClock.now
            while ends == 0, .now - start < limit { try? await Task.sleep(for: .milliseconds(10)) }
            return ends > 0
        }

        func letGo() {
            app.terminate()
            app.waitUntilExit()
        }
    }

    @Test func aCrashLocksTheMac() async throws {
        let watched = try Watched()
        kill(watched.app.processIdentifier, SIGKILL)
        #expect(await watched.ends() && watched.locks == 1)
    }

    @Test func aMacThatWontLockIsTriedAgainUntilItDoes() async throws {
        let watched = try Watched(refusals: 30)
        kill(watched.app.processIdentifier, SIGKILL)
        #expect(await watched.ends() && watched.locks == 31)
    }

    @Test func aHangEndsHerAndLocksTheMac() async throws {
        let watched = try Watched(tick: .milliseconds(50))
        #expect(await watched.ends() && watched.locks == 1)
        watched.app.waitUntilExit()
        #expect(watched.app.terminationReason == .uncaughtSignal)
    }

    @Test func onceItLocksItSignalsNoProcess() async throws {
        let watched = try Watched(locksIn: .milliseconds(500)), guardian = try #require(watched.guardian)
        defer { watched.letGo() }
        try watched.pipe.fileHandleForWriting.close()
        while watched.locks == 0 { try await Task.sleep(for: .milliseconds(1)) }
        for _ in 0..<20 { guardian.lookForTheBeat() }
        #expect(await watched.ends() && watched.locks == 1 && watched.app.isRunning)
    }

    @Test func aBeatNowAndThenIsEnough() async throws {
        let watched = try Watched(), guardian = try #require(watched.guardian)
        defer { watched.letGo() }
        for _ in 0..<20 {
            for _ in 0..<8 { guardian.lookForTheBeat() }
            guardian.hear(Data("b".utf8))
        }
        #expect(watched.app.isRunning)
        for _ in 0..<9 { guardian.lookForTheBeat() }
        #expect(await watched.ends() && watched.locks == 1)
    }

    @Test func aClosedPipeLocksTheMac() async throws {
        let watched = try Watched()
        defer { watched.letGo() }
        try watched.pipe.fileHandleForWriting.close()
        #expect(await watched.ends() && watched.locks == 1)
    }

    @Test func onceDismissedItLeavesTheMacOpen() async throws {
        let watched = try Watched()
        LockGuard.beat(to: watched.pipe.fileHandleForWriting)
        LockGuard.dismiss(watched.pipe.fileHandleForWriting)
        #expect(await watched.ends())
        watched.letGo()
        try await Task.sleep(for: .milliseconds(200))
        #expect(watched.locks == 0 && watched.ends == 1)
    }

    @Test func anAppThatEndedBeforeItLooksLocksTheMac() async throws {
        var isLocked = false, hasEnded = false
        let pipe = Pipe(), guardian = LockGuard(watching: 1, hearing: pipe.fileHandleForReading, lock: { isLocked = true }, end: { hasEnded = true })
        for _ in 0..<500 where !hasEnded { try await Task.sleep(for: .milliseconds(10)) }
        withExtendedLifetime(guardian) { #expect(isLocked && hasEnded) }
    }
}
