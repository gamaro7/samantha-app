import Foundation
import SwiftUI

@MainActor
enum FrameTimes {
    static func render(_ size: CGSize, _ draw: @escaping (GraphicsContext, CGRect) -> Void) -> Double {
        let renderer = ImageRenderer(content: Canvas { context, size in draw(context, CGRect(origin: .zero, size: size)) }.frame(width: size.width, height: size.height))
        renderer.scale = 2
        let clock = ContinuousClock(), start = clock.now
        _ = renderer.cgImage
        let spent = (clock.now - start).components
        return Double(spent.seconds) * 1_000 + Double(spent.attoseconds) / 1e15
    }

    static func withEveryCoreBusy<T>(_ work: () throws -> T) rethrows -> T {
        let busy = Busy()
        for _ in 0..<ProcessInfo.processInfo.activeProcessorCount {
            Thread.detachNewThread {
                var sum = 0.0
                while busy.isOn { for i in 0..<10_000 { sum += sin(Double(i)) } }
                busy.keep(sum)
            }
        }
        defer { busy.stop() }
        return try work()
    }

    static func isFinite(_ box: CGRect) -> Bool { [box.minX, box.minY, box.maxX, box.maxY].allSatisfy(\.isFinite) }

    static func percentile(_ values: [Double], _ share: Double) -> Double {
        let sorted = values.sorted()
        return sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count) * share))]
    }

    static func mean<S: Collection<Double>>(_ values: S) -> Double { values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count) }
    static func format(_ value: Double) -> String { String(format: "%.2f", value) }

    static func residentMegabytes() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.resident_size) / 1_048_576 : 0
    }
}

private final class Busy: @unchecked Sendable {
    private let lock = NSLock()
    private var on = true
    private var kept = 0.0

    var isOn: Bool { lock.withLock { on } }
    func stop() { lock.withLock { on = false } }
    func keep(_ sum: Double) { lock.withLock { kept += sum } }
}
