import Foundation
import Synchronization

extension Brain {
    /// The same as `turn`, but asks a second time when nothing arrives within `patience`, and then gives up.
    public func turn(_ input: TurnInput, patience: Duration) -> AsyncThrowingStream<BrainEvent, Error> {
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
                        try await Task.sleep(for: patience)
                        guard !begun.hasPassed else { return }
                        late.pass()
                        await interrupt()
                        reading.cancel()
                    }
                    let result = await withTaskCancellationHandler { await reading.result } onCancel: { reading.cancel() }
                    watch.cancel()
                    guard late.hasPassed, !begun.hasPassed else {
                        switch result {
                        case .success: continuation.finish()
                        case .failure(let error): continuation.finish(throwing: error)
                        }
                        return
                    }
                    if Task.isCancelled { return continuation.finish() }
                    if isLast { continuation.finish(throwing: BrainError.unavailable) }
                }
            }
            continuation.onTermination = { _ in work.cancel() }
        }
    }
}

/// Something that happens once.
private final class Moment: Sendable {
    private let passed = Atomic(false)
    func pass() { passed.store(true, ordering: .sequentiallyConsistent) }
    var hasPassed: Bool { passed.load(ordering: .sequentiallyConsistent) }
}
