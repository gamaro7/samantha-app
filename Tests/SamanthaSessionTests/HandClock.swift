import Foundation
import SamanthaCore
import Synchronization
import Testing

final class HandClock: Sendable {
    private struct Sleeper {
        let due: ContinuousClock.Instant, wake: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now = ContinuousClock.now, sleepers: [UUID: Sleeper] = [:]
    }

    private let state = Mutex(State())

    var timekeeper: Timekeeper { Timekeeper(now: { self.state.withLock(\.now) }, sleep: { try await self.sleep(for: $0) }) }

    func advance(_ time: Duration) {
        let woken = state.withLock { state in
            state.now += time
            let due = state.sleepers.filter { $0.value.due <= state.now }
            for id in due.keys { state.sleepers[id] = nil }
            return due.values.map(\.wake)
        }
        for wake in woken { wake.resume() }
    }

    func isWaited(for time: Duration) async {
        for _ in 0..<4_000 {
            if state.withLock({ state in state.sleepers.values.contains { $0.due <= state.now + time } }) { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("Nothing waits for \(time)")
    }

    func pass(_ time: Duration) async {
        await isWaited(for: time)
        advance(time)
    }

    private func sleep(for time: Duration) async throws {
        guard time > .zero else { return }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { wake in
                let isCancelled = state.withLock { state in
                    let isCancelled = Task.isCancelled
                    if !isCancelled { state.sleepers[id] = Sleeper(due: state.now + time, wake: wake) }
                    return isCancelled
                }
                if isCancelled { wake.resume(throwing: CancellationError()) }
            }
        } onCancel: {
            state.withLock { $0.sleepers.removeValue(forKey: id) }?.wake.resume(throwing: CancellationError())
        }
    }
}
