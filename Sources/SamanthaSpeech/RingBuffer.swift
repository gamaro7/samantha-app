import Synchronization

/// Carries samples off the audio thread. One writer and one reader, with no locks or allocation on either side.
final class RingBuffer: @unchecked Sendable {
    private let storage: UnsafeMutablePointer<Float>
    private let mask: Int
    private let written = Atomic<Int>(0)
    private let taken = Atomic<Int>(0)

    /// `capacity` is rounded up to a power of two.
    init(capacity: Int) {
        var size = 1
        while size < capacity { size *= 2 }
        mask = size - 1
        storage = .allocate(capacity: size)
        storage.initialize(repeating: 0, count: size)
    }

    deinit { storage.deallocate() }

    /// Drops the samples when the reader has fallen a whole buffer behind.
    func write(_ samples: UnsafePointer<Float>, count: Int) {
        let end = written.load(ordering: .relaxed)
        guard end - taken.load(ordering: .acquiring) + count <= mask + 1 else { return }
        for i in 0..<count { storage[(end + i) & mask] = samples[i] }
        written.store(end + count, ordering: .releasing)
    }

    func read() -> [Float] {
        let start = taken.load(ordering: .relaxed)
        let end = written.load(ordering: .acquiring)
        let samples = (start..<end).map { storage[$0 & mask] }
        taken.store(end, ordering: .releasing)
        return samples
    }
}
