import Foundation
import SamanthaCore
import Synchronization

extension Brain {
    public func turn(_ input: TurnInput, patience: Duration, clock: Timekeeper = Timekeeper()) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            let work = Task {
                for isLast in [false, true] {
                    let begun = Moment(), late = Moment()
                    let reading = Task {
                        for try await event in turn(input) {
                            begun.pass()
                            continuation.yield(event)
                        }
                    }
                    let watch = Task {
                        try await clock.sleep(patience)
                        guard !begun.hasPassed else { return }
                        late.pass()
                        if !input.isAside { await interrupt() }
                        reading.cancel()
                    }
                    let result = await withTaskCancellationHandler { await reading.result } onCancel: { reading.cancel() }
                    watch.cancel()
                    if Task.isCancelled { return continuation.finish() }
                    let outcome = late.hasPassed && !begun.hasPassed ? .failure(BrainError.unavailable) : result
                    if !isLast, !begun.hasPassed, case .failure(let error as BrainError) = outcome, error.mayPass {
                        if !late.hasPassed, (try? await clock.sleep(BrainError.pauseBeforeAgain)) == nil { return continuation.finish() }
                        continue
                    }
                    switch outcome {
                    case .success: continuation.finish()
                    case .failure(let error): continuation.finish(throwing: error)
                    }
                    return
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }
}

private final class Moment: Sendable {
    private let passed = Atomic(false)
    func pass() { passed.store(true, ordering: .sequentiallyConsistent) }
    var hasPassed: Bool { passed.load(ordering: .sequentiallyConsistent) }
}
