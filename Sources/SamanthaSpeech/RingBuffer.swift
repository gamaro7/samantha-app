import AVFoundation
import Synchronization

package final class RingBuffer: @unchecked Sendable {
    private let storage: UnsafeMutablePointer<Float>
    private let mask: Int
    private let written = Atomic<Int>(0)
    private let taken = Atomic<Int>(0)

    package init(capacity: Int) {
        var size = 1
        while size < capacity { size *= 2 }
        mask = size - 1
        storage = .allocate(capacity: size)
        storage.initialize(repeating: 0, count: size)
    }

    deinit { storage.deallocate() }

    package func makeSink() -> AVAudioSinkNode {
        AVAudioSinkNode { _, frames, list in
            guard let data = list.pointee.mBuffers.mData else { return noErr }
            self.write(data.assumingMemoryBound(to: Float.self), count: Int(frames))
            return noErr
        }
    }

    package func write(_ samples: UnsafePointer<Float>, count: Int) {
        let end = written.load(ordering: .relaxed)
        guard end - taken.load(ordering: .acquiring) + count <= mask + 1 else { return }
        for i in 0..<count { storage[(end + i) & mask] = samples[i] }
        written.store(end + count, ordering: .releasing)
    }

    package func read() -> [Float] {
        let start = taken.load(ordering: .relaxed)
        let end = written.load(ordering: .acquiring)
        let samples = (start..<end).map { storage[$0 & mask] }
        taken.store(end, ordering: .releasing)
        return samples
    }
}
