import Foundation

@MainActor
public final class LockGuard {
    private static let stands = Data("d".utf8), mostMissed = 8
    private let parent: pid_t
    private let lock: () async throws -> Void, end: () -> Void, pause: Duration
    private var missed = 0, isLocking = false
    private var ended: (any DispatchSourceProcess)?, check: (any DispatchSourceTimer)?

    public init(
        watching parent: pid_t, hearing input: FileHandle, tick: DispatchTimeInterval = .milliseconds(500), pause: Duration = ScreenLock.pause,
        lock: @escaping () async throws -> Void, end: @escaping () -> Void
    ) {
        (self.parent, self.pause, self.lock, self.end) = (parent, pause, lock, end)
        let ended = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
        ended.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.lockAndEnd() } }
        ended.resume()
        let check = DispatchSource.makeTimerSource(queue: .main)
        check.schedule(deadline: .now() + tick, repeating: tick)
        check.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.lookForTheBeat() } }
        check.resume()
        (self.ended, self.check) = (ended, check)
        if parent == 1 { lockAndEnd() }
        Thread.detachNewThread { [weak self] in
            var isOpen = true
            while isOpen {
                let received = input.availableData
                isOpen = !received.isEmpty
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.hear(received) } }
            }
        }
    }

    public static func beat(to guardian: FileHandle) { try? guardian.write(contentsOf: Data("b".utf8)) }
    public static func dismiss(_ guardian: FileHandle) {
        try? guardian.write(contentsOf: stands)
        try? guardian.close()
    }

    func hear(_ received: Data) {
        if received.contains(Self.stands) { return finish() }
        if received.isEmpty { lockAndEnd() } else { missed = 0 }
    }

    func lookForTheBeat() {
        guard !isLocking else { return }
        missed += 1
        guard missed > Self.mostMissed else { return }
        kill(parent, SIGKILL)
        lockAndEnd()
    }

    private func lockAndEnd() {
        guard ended != nil, !isLocking else { return }
        isLocking = true
        Task {
            while ended != nil {
                do {
                    try await lock()
                    finish()
                } catch { try? await Task.sleep(for: pause) }
            }
        }
    }

    private func finish() {
        guard let ended, let check else { return }
        ended.cancel()
        check.cancel()
        (self.ended, self.check) = (nil, nil)
        end()
    }
}
